"""Compare sensor-only MILUV localization runs against motion capture."""
import argparse
import csv
import json
from pathlib import Path
import subprocess

import numpy as np

from miluv import poses
from miluv_fetch import DEFAULT, fetch, fetch_sensors
from miluv_score import paired_summary, verify_comparison, verify_report
from miluv_sensors import prepare, ROBOTS


ROOT = Path(__file__).resolve().parents[1]
MODES = ("anchors", "cooperative")
SOURCE = "Shalaby et al., MILUV v1, {}, https://doi.org/10.25452/figshare.plus.28386041.v1"


def dump(path, data):
    path.write_text(json.dumps(data, allow_nan=False, ensure_ascii=False, indent=2) + "\n",
                    encoding="utf8")


def read_estimate(path, ticks):
    by_robot = {r: [] for r in ROBOTS}
    with path.open(encoding="utf8", newline="") as stream:
        rows = csv.DictReader(stream)
        if rows.fieldnames != ["t_ns", "robot_id", "x", "y", "z"]:
            raise ValueError(f"unexpected estimate columns in {path}")
        for row in rows:
            robot = row["robot_id"]
            values = by_robot[robot]
            if len(values) >= len(ticks) or int(row["t_ns"]) != ticks[len(values)]:
                raise ValueError(f"{path}: unexpected timestamp for {robot}")
            values.append([float(row[k]) for k in "xyz"])
    for robot, values in by_robot.items():
        if len(values) != len(ticks) or not np.isfinite(values).all():
            raise ValueError(f"{path}: incomplete or nonfinite estimate for {robot}")
    return {r: np.asarray(v) for r, v in by_robot.items()}


def reference_xyz(path, ticks):
    trajectory = poses(path)
    times = trajectory[:, 0].astype(np.int64)
    if not np.all(np.diff(times) > 0) or times[0] > ticks[0] or times[-1] < ticks[-1]:
        raise ValueError(f"{path}: invalid motion-capture time support")
    left = np.searchsorted(times, ticks, side="right") - 1
    right = np.searchsorted(times, ticks)
    gap = int(np.max(times[right] - times[left]))
    if gap > 50_000_000:
        raise ValueError(f"{path}: motion-capture gap exceeds 50 ms")
    return np.column_stack([np.interp(ticks, times, axis) for axis in trajectory[:, 1:4].T]), gap


def write_reference(path, reference, ticks):
    with path.open("w", encoding="utf8", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(["t_ns", "robot_id", "x", "y", "z"])
        for i, t in enumerate(ticks):
            for robot in ROBOTS:
                writer.writerow([t, robot, *reference[robot][i]])


def config(mode, flight=DEFAULT):
    cfg = json.loads((ROOT / "examples/pair.json").read_text(encoding="utf8"))
    cfg.update(anchor=ROBOTS[0], alignment="none")
    # Source identifies the experiment. The filenames identify the two algorithms.
    for side, name in (("reference", "reference"), ("estimate", mode)):
        cfg[side][0].update(frame="vicon", clock="miluv", path=name + ".csv",
                            source=f"MILUV_{flight}_" + side)
    return cfg


def studio_run(out, mode, flight=DEFAULT):
    names = dict(reference="reference.csv", estimate=mode + ".csv", config=mode + ".json")
    files = {k: (out / name).read_text(encoding="utf8") for k, name in names.items()}
    return dict(type="fleet", name=mode.capitalize(), names=names,
                note=SOURCE.format(flight) + " · CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)"
                " · resampled mocap / offline UWB + height estimates",
                request=dict(**files, format="csv", estimate_format="csv", alignment="none",
                             offset_ns="0", tolerance_ns="0", rotation="", sync_mode="",
                             interpolate_ns="", threshold_m="0.1"),
                view=dict(index=0, metric="raw:ifo001", member=ROBOTS[0], limit="", panel="path"))


def check_record(report, path):
    saved = json.loads(path.read_text(encoding="utf8"))
    for field in ("source", "evaluation_ns", "step_ns", "sensor_counts", "mocap_max_bracket_ns"):
        np.testing.assert_equal(report[field], saved[field], err_msg=field)
    for mode, metrics in report["rmse_m"].items():
        for metric, value in metrics.items():
            np.testing.assert_allclose(value, saved["rmse_m"][mode][metric],
                                       atol=1e-5, rtol=0, err_msg=mode + " " + metric)
    for label, summary in report["comparison"].items():
        expected = saved["comparison"][label]
        for key in ("improved_ticks", "worse_ticks", "tied_ticks"):
            np.testing.assert_equal(summary[key], expected[key], err_msg=label)
        for key in ("anchors_rmse_m", "cooperative_rmse_m", "reduction_percent"):
            atol = 0.02 if key == "reduction_percent" else 1e-5
            np.testing.assert_allclose(summary[key], expected[key], atol=atol, rtol=0, err_msg=label)


def run(bench, cli, cache, out, expected=None):
    start, stop, step = 16_000_000_000, 44_000_000_000, 100_000_000
    ticks = np.arange(start, stop, step, dtype=np.int64)
    out.mkdir(parents=True, exist_ok=False)
    packet, sensors = prepare(fetch_sensors(cache), ticks)
    dump(out / "observations.json", packet)
    # Both estimates must exist and cover the fixed grid before accessing any
    # reference trajectory. A failed window must never shorten the scoring axis.
    subprocess.run([bench, "--miluv", out], check=True)
    estimates = {m: read_estimate(out / (m + ".csv"), ticks) for m in MODES}
    truth, gaps = {}, {}
    for robot, path in fetch(cache).items():
        truth[robot], gaps[robot] = reference_xyz(path, ticks)
    write_reference(out / "reference.csv", truth, ticks)
    results, errors = {}, {}
    for mode in MODES:
        job = out / (mode + ".json")
        dump(job, config(mode))
        subprocess.run([cli, "eval", "--config", job, "--out", out / mode], check=True)
        results[mode], errors[mode] = verify_report(out / mode, ticks, truth, estimates[mode])
    subprocess.run([cli, "compare", "--out", out / "compare", *(out / m for m in MODES)], check=True)
    verify_comparison(out / "compare", ticks, results)
    version = subprocess.check_output([cli, "--version"], text=True).strip()
    report = dict(source=SOURCE.format(DEFAULT), license="CC BY 4.0", engine=version,
                  evaluation_ns=[str(start), str(stop)], step_ns=str(step),
                  sensor_counts=sensors, mocap_max_bracket_ns=gaps, rmse_m=results,
                  comparison=paired_summary(errors["anchors"], errors["cooperative"]))
    dump(out / "validation.json", report)
    project = dict(schema="moonevo.project/1", title="MILUV · default_3_random_0",
                   studio="MoonEvo Studio · v" + version, runs=[studio_run(out, m) for m in MODES])
    dump(out / "miluv.moonevo.json", project)
    if expected:
        check_record(report, expected)
    print(json.dumps(report["comparison"], indent=2))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ("bench", "cli", "cache", "out"):
        parser.add_argument(arg, type=Path)
    parser.add_argument("--expect", type=Path, help="also check a recorded validation.json")
    args = parser.parse_args()
    run(args.bench.resolve(), args.cli.resolve(), args.cache, args.out, args.expect)
