"""Independent position-only checks for the MILUV three-robot localization runs."""
import csv
from itertools import combinations
import json
from pathlib import Path

import numpy as np

from miluv_sensors import ROBOTS


def _axis(ticks, subset):
    if (ticks.ndim != 1 or not ticks.size or ticks.dtype != np.int64
            or np.any(np.diff(ticks) <= 0) or np.any(ticks % 100_000_000)):
        raise ValueError("Expected an increasing subset of the 10 Hz grid")
    if not subset and not np.array_equal(ticks, np.arange(160, 440) * 100_000_000):
        raise ValueError("Expected 280 timestamps at 10 Hz in integer nanoseconds")
    return [str(t) for t in ticks]


def _check_stats(key, stats, values):
    np.testing.assert_equal([stats["total"], stats["valid"]], [len(values)] * 2, err_msg=key)
    rmse = float(np.sqrt(np.mean(values ** 2)))
    fields = ("mean", "rmse", "median", "p95", "maximum")
    expected = [np.mean(values), rmse, np.median(values), np.percentile(values, 95), np.max(values)]
    np.testing.assert_allclose([stats[k] for k in fields], expected, err_msg=key,
                               atol=1e-9, rtol=1e-9, equal_nan=False)
    return rmse


def verify_report(folder: Path, ticks, reference, estimate, *, subset=False):
    """Check every position and signed/absolute separation error against input arrays."""
    times = _axis(ticks, subset)
    for tracks in (reference, estimate):
        if sorted(tracks) != list(ROBOTS):
            raise ValueError("Expected exactly three MILUV robots")
        for robot, xyz in tracks.items():
            if xyz.shape != (len(times), 3) or not np.isfinite(xyz).all():
                raise ValueError(f"Missing or invalid positions for {robot}")

    expected = {"raw:" + k: np.linalg.norm(estimate[k] - reference[k], axis=1) for k in ROBOTS}
    for a, b in combinations(ROBOTS, 2):
        key = a + "|" + b
        delta = (np.linalg.norm(estimate[b] - estimate[a], axis=1)
                 - np.linalg.norm(reference[b] - reference[a], axis=1))
        expected["distance:" + key] = delta
        expected["distance_abs:" + key] = np.abs(delta)

    actual = {key: [] for key in expected}
    with (folder / "samples.csv").open(encoding="utf-8", newline="") as stream:
        for row in csv.DictReader(stream):
            if row["metric"] not in ("raw", "distance", "distance_abs"):
                continue
            key = row["metric"] + ":" + row["id"]
            i = len(actual[key])
            if i >= len(times) or row["valid"] != "1" or row["t_ns"] != times[i]:
                raise ValueError(f"{folder}: invalid or misaligned {key} at row time {row['t_ns']}")
            actual[key].append(float(row["value"]))
    for key, values in actual.items():
        if len(values) != len(times):
            raise ValueError(f"{folder}: incomplete samples for {key}")
        np.testing.assert_allclose(values, expected[key], err_msg=key,
                                   atol=1e-9, rtol=1e-9, equal_nan=False)

    report = json.loads((folder / "summary.json").read_text(encoding="utf-8"))
    np.testing.assert_equal([report["frames"], report["complete"]], [len(times)] * 2)
    np.testing.assert_equal([report["evaluation_start_ns"], report["evaluation_last_ns"]],
                            [times[0], times[-1]])
    np.testing.assert_equal(report["config"]["alignment"], "none")
    np.testing.assert_equal(report["alignment"]["transforms"], {})
    metrics = report["metrics"]
    expected["raw:team"] = np.concatenate([expected["raw:" + k] for k in ROBOTS])
    result = {}
    for key, values in expected.items():
        rmse = _check_stats(key, metrics[key], values)
        if not key.startswith("distance:"):
            result[key] = rmse
    # Keep the three equally sampled robots and the three unordered pairs
    # separate. A smaller pooled RMSE need not mean a win on every frame.
    frame_mse = {}
    for label, prefix in (("position", "raw:"), ("separation", "distance_abs:")):
        rows = [v for k, v in actual.items() if k.startswith(prefix)]
        frame_mse[label] = np.mean(np.square(rows), axis=0)
    return result, frame_mse


def paired_summary(anchors, cooperative):
    summary = {}
    for label, baseline in anchors.items():
        joint = cooperative[label]
        a, b = float(np.sqrt(baseline.mean())), float(np.sqrt(joint.mean()))
        summary[label] = dict(anchors_rmse_m=a, cooperative_rmse_m=b,
                              reduction_percent=100 * (1 - b/a) if a else None,
                              improved_ticks=int(np.sum(joint < baseline)),
                              worse_ticks=int(np.sum(joint > baseline)),
                              tied_ticks=int(np.sum(joint == baseline)))
    return summary


def verify_comparison(folder: Path, ticks, results, *, subset=False):
    """Compare reports share the full position grid. No body-frame poses are available."""
    times = _axis(ticks, subset)
    data = json.loads((folder / "comparison.json").read_text(encoding="utf-8"))
    np.testing.assert_equal(data["labels"], list(results))
    np.testing.assert_equal(data["pair_rows"], [])
    np.testing.assert_equal(sorted(row["metric"] for row in data["rows"]),
                            ["raw:" + k for k in ROBOTS])
    for row in data["rows"]:
        key = row["metric"]
        np.testing.assert_equal(row["unit"], "m")
        np.testing.assert_equal(row["times_ns"], times, err_msg=key)
        np.testing.assert_equal([row["common"], row["union_frames"]], [len(times)] * 2)
        for run, result in zip(row["runs"], results.values(), strict=True):
            np.testing.assert_equal([run["available"], run["total"]], [len(times)] * 2)
            np.testing.assert_allclose(run["rmse"], result[key], err_msg=key, atol=1e-9, rtol=1e-9)
    for summary, result in zip(data["aggregates"]["raw"], results.values(), strict=True):
        np.testing.assert_equal([summary["series"], summary["samples"]], [3, 3 * len(times)])
        np.testing.assert_allclose([summary["equal_series"], summary["equal_samples"]],
                                   [result["raw:team"]] * 2, atol=1e-9, rtol=1e-9)
