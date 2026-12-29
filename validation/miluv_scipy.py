"""Refit all MILUV windows with SciPy. No ground truth or MoonBit seeds."""
import argparse
import json
from pathlib import Path

import numpy as np
from scipy.optimize import least_squares

from miluv_localization import MODES, read_estimate
from miluv_sensors import ROBOTS


def solve_window(t, rows):
    """Fit planar position, velocity and yaw using numerical derivatives."""
    dt = np.array([int(r["time"]) - t for r in rows]) * 1e-9
    measured = np.array([r["distance"] for r in rows])
    src, dst = (np.array([r[k]["robot"] for r in rows]) for k in "ab")
    a, b = (np.array([[r[k]["offset"][c] for c in "xyz"] for r in rows]) for k in "ab")
    # Complex multiplication by exp(i*yaw) rotates horizontal tag offsets.
    arm_a, arm_b = (p[:, 0] + 1j * p[:, 1] for p in (a, b))
    dz2 = (a[:, 2] - b[:, 2]) ** 2

    def fit(initial, mask):
        i, j = src[mask], dst[mask]
        time, ranges, vertical = dt[mask], measured[mask], dz2[mask]
        u, v = arm_a[mask], arm_b[mask]

        def residual(state):
            x, y, vx, vy, yaw = state.reshape(-1, 5).T
            p, speed, rotation = x + 1j*y, vx + 1j*vy, np.exp(1j*yaw)
            if len(x) == 1:  # One robot, all destinations are fixed anchors.
                start, end = p + time*speed + rotation*u, v
            else:
                start = p[i] + time*speed[i] + rotation[i]*u
                end = np.where(j == -1, v, p[j] + time*speed[j] + rotation[j]*v)
            return np.sqrt(np.abs(start - end)**2 + vertical) - ranges

        result = least_squares(residual, initial, loss="soft_l1", f_scale=0.1,
                               gtol=1e-11, ftol=1e-12, xtol=1e-12)
        if not result.success:
            raise RuntimeError(f"SciPy failed at {t} ns: {result.message}")
        return result

    individual = []
    for robot in range(len(ROBOTS)):
        mask = (src == robot) & (dst == -1)
        xy = b[mask, :2]
        # Fit x²+y² as an independent nuisance parameter in the seed.
        design = np.c_[2*xy, -np.ones(len(xy))]
        rhs = np.sum(xy**2, axis=1) + dz2[mask] - measured[mask]**2
        seed, _, rank, _ = np.linalg.lstsq(design, rhs, rcond=None)
        if rank < 3 or len(xy) < 5:
            raise ValueError(f"Insufficient anchor geometry for {ROBOTS[robot]} at {t} ns")
        starts = (fit(np.r_[seed[:2], 0, 0, k*np.pi/2], mask) for k in range(4))
        individual.append(min(starts, key=lambda r: r.cost).x)
    joint = fit(np.concatenate(individual), slice(None))
    return {"anchors": np.array(individual)[:, :2],
            "cooperative": joint.x.reshape(-1, 5)[:, :2]}


def compare(folder):
    packet = json.loads((folder / "observations.json").read_text(encoding="utf8"))
    ticks = np.array([int(r["time"]) for r in packet["ticks"]], dtype=np.int64)
    heights = np.array([r["heights"] for r in packet["ticks"]])
    ranges = packet["ranges"]
    times = np.array([int(r["time"]) for r in ranges], dtype=np.int64)
    if not len(ticks) or np.any(np.diff(ticks) <= 0) or np.any(np.diff(times) < 0):
        raise ValueError("Invalid evaluation grid or unordered observations")
    solutions = []
    for t in ticks:
        left, right = np.searchsorted(times, [t - 500_000_000, t + 500_000_000])
        solutions.append(solve_window(t, ranges[left:right]))

    # Different optimizers can reach distinct local minima. Report all such
    # disagreements without discarding points or using them as pass/fail gates.
    for mode in MODES:
        data = read_estimate(folder / (mode + ".csv"), ticks)
        native = np.stack([data[r] for r in ROBOTS], axis=1)
        np.testing.assert_array_equal(native[:, :, 2], heights)
        scipy_xy = np.stack([s[mode] for s in solutions])
        delta = np.linalg.norm(native[:, :, :2] - scipy_xy, axis=2)
        large = np.argwhere(delta > 1e-4)
        print(f"{mode} xy differences (m), n={delta.size}, median={np.median(delta):.8g}, "
              f"p99={np.percentile(delta, 99):.8g}, max={delta.max():.8g}, >0.1 mm={len(large)}")
        for k, robot in large:
            print(f"  {ticks[k]} ns  {ROBOTS[robot]}  {delta[k, robot]:.8g} m")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="output directory from miluv_localization.py")
    compare(parser.parse_args().folder)
