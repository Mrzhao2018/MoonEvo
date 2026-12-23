"""Validate reconstruction on held-out MILUV motion-capture samples."""
import csv
from decimal import Decimal
import json
from pathlib import Path
import subprocess
import sys

import numpy as np
from scipy.spatial.transform import Rotation, Slerp
from miluv_fetch import fetch


def poses(path):
    rows = []
    with path.open(encoding="utf8") as stream:
        for row in csv.DictReader(stream):
            t = int((Decimal(row["timestamp"]) * 10**9).to_integral_value())
            if 15_000_000_000 <= t < 45_000_000_000:
                xyz = [float(row["pose.position."+a]) for a in "xyz"]
                q = [float(row["pose.orientation."+a]) for a in "xyzw"]
                if not np.isfinite(xyz+q).all() or not np.isclose(np.linalg.norm(q), 1):
                    raise ValueError("invalid pose")
                rows.append((t, *xyz, *q))
    data = np.array(rows)
    assert np.all(np.diff(data[:, 0]) > 0)
    return data


def write_csv(path, streams):
    with path.open("w", newline="", encoding="utf8") as out:
        writer = csv.writer(out)
        writer.writerow("t_ns,robot_id,x,y,z,qx,qy,qz,qw".split(","))
        for robot, track in streams.items():
            for t, *pose in track:
                writer.writerow([int(t), robot, *pose])


def resample(track, ticks):
    t = track[:, 0]
    assert np.diff(t).max() <= 300_000_000
    p = np.column_stack([np.interp(ticks, t, v) for v in track[:, 1:4].T])
    return p, Slerp(t, Rotation.from_quat(track[:, 4:]))(ticks)


def check(folder, full, reduced, ticks):
    truth = {k: resample(v, ticks) for k, v in full.items()}
    estimate = {k: resample(v, ticks) for k, v in reduced.items()}
    expected = {}
    for i, a in enumerate(full):
        p, r = truth[a]
        x, u = estimate[a]
        expected["raw:"+a] = np.linalg.norm(p-x, axis=1)
        for b in list(full)[i+1:]:
            q, s = truth[b]
            y, v = estimate[b]
            key = a+"|"+b
            delta = r.inv().apply(q-p) - u.inv().apply(y-x)
            expected["relative_position_m:"+key] = np.linalg.norm(delta, axis=1)
            rotation = (r.inv()*s).inv()*(u.inv()*v)
            expected["relative_rotation_deg:"+key] = np.degrees(rotation.magnitude())
    actual = {k: [] for k in expected}
    with (folder / "samples.csv").open() as stream:
        for row in csv.DictReader(stream):
            k = row["metric"]+":"+row["id"]
            if k in actual:
                assert row["valid"] == "1" and int(row["t_ns"]) == ticks[len(actual[k])]
                actual[k].append(float(row["value"]))
    for k, values in actual.items():
        np.testing.assert_allclose(values, expected[k], atol=1e-8, rtol=1e-8)
    return {k: float(np.sqrt(np.mean(np.square(values)))) for k, values in actual.items()}


def main(exe, cache, out):
    tracks = {k: poses(p) for k, p in fetch(cache).items()}
    # The same held-out reference ticks for both strides. Other robots have
    # asynchronous observations, so exclude any coincident retained ticks.
    axis = tracks["ifo001"][:, 0]
    ticks = axis[(axis >= 16e9) & (axis < 44e9)]
    ticks = np.setdiff1d(ticks, np.concatenate([p[::10, 0] for p in tracks.values()]))
    assert len(ticks) > 2000
    reference = dict(tracks)
    reference["ifo001"] = tracks["ifo001"][np.isin(axis, ticks)]
    cfg = json.loads((Path(__file__).resolve().parents[1]/"examples/pair.json").read_text())
    cfg.update(anchor="ifo001", alignment="none", eval_ns=["16000000000","44000000000"])
    for side in ("reference", "estimate"):
        cfg[side][0].update(frame="mocap", clock="miluv", source="MILUV_default_3_random_0_"+side)
    out.mkdir(parents=True, exist_ok=False)
    write_csv(out/"reference.csv", reference)
    results = {"held_out_ticks": len(ticks), "input_rows": {k: len(p) for k,p in tracks.items()}}
    for stride in (10, 20):
        reduced = {k: p[::stride] for k,p in tracks.items()}
        label = f"stride-{stride}"
        cfg["estimate"][0]["path"] = label+".csv"
        write_csv(out/(label+".csv"), reduced)
        config = out/(label+".json")
        config.write_text(json.dumps(cfg, indent=2))
        subprocess.run([exe, "eval", "--config", config, "--out", out/label,
                        "--interpolate-ns", "300000000"], check=True)
        results[label] = check(out/label, tracks, reduced, ticks)
    subprocess.run([exe, "compare", "--out", out/"compare", out/"stride-10", out/"stride-20"], check=True)
    comparison = json.loads((out / "compare/comparison.json").read_text())
    combined = comparison["rows"] + comparison["pair_rows"]
    assert len(combined) == 9
    for row in combined:
        assert row["common"] == len(ticks)
        for run, stride in zip(row["runs"], (10, 20)):
            np.testing.assert_allclose(run["rmse"], results[f"stride-{stride}"][row["metric"]], atol=1e-8)
    report = json.dumps(results, indent=2)
    (out/"validation.json").write_text(report)
    print(report)


if __name__ == "__main__":
    main(*map(Path, sys.argv[1:]))
