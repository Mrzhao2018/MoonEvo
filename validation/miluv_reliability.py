"""Pair observation warnings with independent, retrospective position errors."""
import csv
from enum import IntFlag
import json
from pathlib import Path

import numpy as np

from miluv_sensors import ROBOTS
from miluv_windows import HEIGHT_LIMIT_M, MIN_XY

REGRESSION_M = 0.10
SEVERE_M = 0.50


class Flag(IntFlag):
    NO_SOLUTION = 1
    ONE_SIDED = 2
    WEAK_XY = 4
    HEIGHT = 8
    TEAM_HEIGHT = 16
    NO_TRUTH = 32
    INSUFFICIENT = 64


def observation_flags(grid):
    """Only local sensors and the anchor solution enter these flags."""
    if (not np.isfinite(grid.xy_min[grid.supported]).all()
            or not np.isnan(grid.xy_min[~grid.supported]).all()
            or not np.isfinite(grid.peak).all()):
        raise ValueError("missing or unexpected geometry or height support")
    flags = np.zeros(grid.count.shape, dtype=np.uint8)
    flags[~grid.ready] |= int(Flag.INSUFFICIENT)
    flags[~grid.supported] |= int(Flag.NO_SOLUTION)
    flags[grid.one_sided] |= int(Flag.ONE_SIDED)
    flags[grid.xy_min < MIN_XY] |= int(Flag.WEAK_XY)
    flags[grid.peak >= HEIGHT_LIMIT_M] |= int(Flag.HEIGHT)
    flags[grid.bad_height] |= int(Flag.TEAM_HEIGHT)
    return flags


def summarize(flight, ticks, flags, a, b):
    """Score a warning only when both errors are available on the original clean grid."""
    delta = b - a
    scored = (flags & int(Flag.NO_SOLUTION | Flag.NO_TRUTH | Flag.TEAM_HEIGHT)) == 0
    if not np.isfinite(delta[scored]).all():
        raise ValueError("missing paired errors")
    one = (flags & int(Flag.ONE_SIDED)) != 0
    weak = (flags & int(Flag.WEAK_XY)) != 0
    warned = scored & (one | weak)
    regression = scored & (delta >= REGRESSION_M)
    severe = scored & (delta >= SEVERE_M)
    def count(mask):
        return int(np.count_nonzero(mask))

    solved = (flags[:, 0] & int(Flag.NO_SOLUTION)) == 0
    missing = (flags[:, 0] & int(Flag.NO_TRUTH)) != 0
    masked = (flags[:, 0] & int(Flag.TEAM_HEIGHT)) != 0
    # Diagnostic counterfactual only. Never change either trajectory or select by truth.
    def rmse(values):
        return round(float(np.sqrt(np.mean(values[scored] ** 2))), 8) if scored.any() else None

    row = dict(flight=flight, candidate_ticks=len(ticks), unsupported_ticks=count(~solved),
               no_mocap_ticks=count(missing), height_excluded_ticks=count(solved & ~missing & masked),
               scored_samples=count(scored), one_sided=count(scored & one), weak_xy=count(scored & weak),
               warned=count(warned), regressions=count(regression),
               warned_regressions=count(warned & regression),
               severe=count(severe), warned_severe=count(warned & severe),
               warned_improvements=count(warned & (delta < 0)),
               cooperative_rmse_m=rmse(b), fallback_rmse_m=rmse(np.where(warned, a, b)),
               worst_t_ns=None, worst_robot=None, worst_delta_m=None)
    if regression.any():
        i, j = np.unravel_index(np.argmax(np.where(regression, delta, -np.inf)), delta.shape)
        row.update(worst_t_ns=int(ticks[i]), worst_robot=ROBOTS[j], worst_delta_m=round(float(delta[i, j]), 8))
    return row


def write_flight(folder, flight, ticks, air, grid, flags, valid=None, modes=None):
    """Keep all candidate rows, including unsupported and height-contaminated windows."""
    flags = flags.copy()
    a = np.full(grid.count.shape, np.nan)
    b = np.full_like(a, np.nan)
    if valid is not None:
        indices = np.flatnonzero(grid.supported)
        flags[indices[~valid]] |= int(Flag.NO_TRUTH)
        for dest, mode in zip((a, b), modes):
            dest[indices[valid]] = mode["position"][valid]
    elif grid.supported.any():
        raise ValueError("missing evaluation of supported windows")
    delta = b - a
    summary = summarize(flight, ticks[air], flags[air], a[air], b[air])
    rows = []
    with (folder / "reliability.csv").open("w", encoding="utf8", newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(["t_ns", "robot_id", "anchor_count", "first_dt_ns", "last_dt_ns",
                         "xy_min", "peak_height_m", "flags", "scored", "anchors_error_m",
                         "cooperative_error_m", "delta_m", "regression_10cm", "severe_50cm"])
        for i in np.flatnonzero(air):
            for j, robot in enumerate(ROBOTS):
                n, f = int(grid.count[i, j]), int(flags[i, j])
                first = int(grid.first[i, j]) if n else None
                last = int(grid.last[i, j]) if n else None
                strength, peak, e0, e1, diff = (
                    float(m[i, j]) if np.isfinite(m[i, j]) else None
                    for m in (grid.xy_min, grid.peak, a, b, delta))
                scored = not (f & (Flag.NO_SOLUTION | Flag.NO_TRUTH | Flag.TEAM_HEIGHT))
                labels = "|".join(bit.name for bit in Flag if bit.value & f)
                writer.writerow([ticks[i], robot, n, first, last, strength, peak, labels, int(scored),
                                 e0, e1, diff, int(diff >= REGRESSION_M) if scored else None,
                                 int(diff >= SEVERE_M) if scored else None])
                rows.append([int(ticks[i])/1e9, j+1, n, first/1e6 if n else None,
                             last/1e6 if n else None, strength, peak, f, e0, e1])
    return summary, dict(flight=flight, rows=rows)


def write_dashboard(out, flights):
    template = Path(__file__).with_suffix(".html").read_text(encoding="utf8")
    data = json.dumps(flights, allow_nan=False, separators=(",", ":")).replace("<", r"\u003c")
    (out / "reliability.html").write_text(template.replace("__RELIABILITY__", data), encoding="utf8")
