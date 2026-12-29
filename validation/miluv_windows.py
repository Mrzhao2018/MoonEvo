"""Sensor support on the full evaluation grid, before loading motion capture."""
import csv
from dataclasses import dataclass

import numpy as np

from miluv_sensors import HALF_WINDOW_NS, MAX_HEIGHT_GAP_NS, ROBOTS

HEIGHT_LIMIT_M = 3.0
MIN_XY = 0.20  # Inverse directional gain > 5 under the local unweighted model.


def peak_heights(series, ticks):
    """Keep the largest actual reading in the padded window for each robot."""
    pad = HALF_WINDOW_NS + MAX_HEIGHT_GAP_NS
    peaks = np.full((len(ticks), len(ROBOTS)), np.nan)
    for i, (times, values) in enumerate(series):
        lo = np.searchsorted(times, ticks - pad)
        hi = np.searchsorted(times, ticks + pad, side="right")
        for j, (start, stop) in enumerate(zip(lo, hi)):
            if stop > start:
                peaks[j, i] = values[start:stop].max()
    return peaks


@dataclass
class Windows:
    count: np.ndarray
    first: np.ndarray
    last: np.ndarray
    ready: np.ndarray
    peak: np.ndarray
    xy_min: np.ndarray

    @property
    def supported(self):
        return self.ready.all(axis=1)

    @property
    def one_sided(self):
        return (self.count > 0) & ((self.first >= 0) | (self.last <= 0))

    @property
    def bracketed(self):
        return self.supported & ~self.one_sided.any(axis=1)

    @property
    def bad_height(self):
        return (self.peak >= HEIGHT_LIMIT_M).any(axis=1)


def anchor_links(packet, robot):
    return [r for r in packet["ranges"] if r["a"]["robot"] == robot and r["b"]["robot"] == -1]


def windows(packet, ticks, peak):
    """Mirror the native initializer's prerequisites, retaining individual support."""
    shape = (len(ticks), len(ROBOTS))
    if peak.shape != shape:
        raise ValueError("expected one height peak per tick and robot")
    grid = Windows(*(np.zeros(shape, dtype=np.int64) for _ in range(3)),
                   np.zeros(shape, dtype=bool), peak, np.full(shape, np.nan))

    def xy(p):
        return p["offset"]["x"], p["offset"]["y"]

    for robot in range(len(ROBOTS)):
        links = anchor_links(packet, robot)
        times = np.array([int(r["time"]) for r in links], dtype=np.int64)
        left = np.searchsorted(times, ticks - HALF_WINDOW_NS)
        right = np.searchsorted(times, ticks + HALF_WINDOW_NS)
        grid.count[:, robot] = right - left
        for i, (lo, hi) in enumerate(zip(left, right)):
            if lo == hi:
                continue
            grid.first[i, robot] = times[lo] - ticks[i]
            grid.last[i, robot] = times[hi-1] - ticks[i]
            if hi - lo < 5 or times[lo] == times[hi-1]:
                continue
            subset = links[lo:hi]
            # All triples in the five published surveys are non-collinear (tested).
            tags = {xy(link["a"]) for link in subset}
            anchors = {xy(link["b"]) for link in subset}
            grid.ready[i, robot] = len(tags) >= 2 and len(anchors) >= 3
    return grid


def projected_strength(links, ticks, xy, states):
    """Independently project away velocity and yaw with an SVD at the anchor solution."""
    times = np.array([int(r["time"]) for r in links], dtype=np.int64)
    start = np.searchsorted(times, ticks - HALF_WINDOW_NS)
    stop = np.searchsorted(times, ticks + HALF_WINDOW_NS)
    # Each row of the padded batch holds just one time window.
    cols = np.arange(max(stop - start))
    active = cols < (stop - start)[:, None]
    idx = np.where(active, start[:, None] + cols, 0)

    def xyz(side):
        return np.asarray([[r[side]["offset"][k] for k in "xyz"] for r in links])[idx]

    dt = (times[idx] - ticks[:, None]) / 1e9
    u, v, z = xyz("a").transpose(2, 0, 1)
    ax, ay, az = xyz("b").transpose(2, 0, 1)
    vx, vy, yaw = states.T[:, :, None]
    c, s = np.cos(yaw), np.sin(yaw)
    rx, ry = c*u - s*v, s*u + c*v
    dx = xy[:, 0, None] + vx*dt + rx - ax
    dy = xy[:, 1, None] + vy*dt + ry - ay
    lengths = np.sqrt(dx**2 + dy**2 + (z-az)**2)
    weight = active / np.maximum(lengths, 1e-12)
    pos = np.stack([dx*weight, dy*weight], axis=2)
    nuisance = np.stack([dx*dt, dy*dt, rx*dy - ry*dx], axis=2) * weight[:, :, None]
    basis, singular, _ = np.linalg.svd(nuisance, full_matrices=False)
    projected = pos - basis @ (basis.swapaxes(1, 2) @ pos)
    strength = np.linalg.svd(projected, compute_uv=False)[:, -1]
    tol = 1e-12 * np.sqrt(stop - start)
    invalid = ((lengths <= 1e-12) & active).any(axis=1) | (singular[:, -1] <= tol)
    return np.where(invalid | (strength <= tol), 0., strength)


def check_geometry(path, grid, packet, ticks, positions):
    """Require native and independent diagnostics to agree for every solved window."""
    selected = np.flatnonzero(grid.supported)
    states = np.empty((len(selected), len(ROBOTS), 3))
    with path.open(encoding="utf8", newline="") as stream:
        rows = csv.reader(stream)
        if next(rows, None) != ["t_ns", "robot_id", "anchor_count", "first_dt_ns",
                                "last_dt_ns", "xy_min", "vx", "vy", "yaw"]:
            raise ValueError("unexpected geometry columns")
        for k, i in enumerate(selected):
            for j, robot in enumerate(ROBOTS):
                row = next(rows, [])
                if len(row) != 9 or row[:5] != [str(ticks[i]), robot, str(grid.count[i, j]),
                                               str(grid.first[i, j]), str(grid.last[i, j])]:
                    raise ValueError(f"wrong anchor support for {robot} at {ticks[i]}")
                grid.xy_min[i, j] = float(row[5])
                states[k, j] = [float(v) for v in row[6:]]
        if next(rows, None) is not None:
            raise ValueError("extra geometry rows")
    strength = grid.xy_min[selected]
    if not (np.isfinite(states).all() and np.isfinite(strength).all() and (strength >= 0).all()):
        raise ValueError("invalid native geometry")
    for j, robot in enumerate(ROBOTS):
        expected = projected_strength(anchor_links(packet, j), ticks[selected],
                                      positions[:, j, :2], states[:, j])
        np.testing.assert_allclose(strength[:, j], expected, rtol=1e-8, atol=1e-9,
                                   err_msg=f"{robot} projected anchor geometry")
