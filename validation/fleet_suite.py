"""Use evo APE on stacked poses and on relative SE(3) trajectories."""
import csv
from itertools import combinations
import json
from pathlib import Path
import subprocess
import sys

import evo
from evo.core import metrics
from evo.core.trajectory import PosePath3D
import numpy as np
from scipy.spatial.transform import Rotation
import miluv


def ape(ref, est, angle=False, align=False):
    a, b = (PosePath3D(poses_se3=p) for p in (ref, est))
    if align:
        b.align(a)
    relation = metrics.PoseRelation
    metric = metrics.APE(relation.rotation_angle_deg if angle else relation.translation_part)
    metric.process_data((a, b))
    return metric.error


def matrices(p, rot):
    out = np.tile(np.eye(4), (len(p), 1, 1))
    out[:, :3, 3] = p
    out[:, :3, :3] = rot.as_matrix()
    return out


def compare(folder, ticks, expected):
    actual = {key: [] for key in expected}
    with (folder/"samples.csv").open() as f:
        for row in csv.DictReader(f):
            key = row["metric"]+":"+row["id"]
            if key in actual:
                assert row["valid"] == "1" and int(row["t_ns"]) == ticks[len(actual[key])]
                actual[key].append(float(row["value"]))
    result = {}
    for key, x in actual.items():
        y = expected[key]
        assert len(x) == len(y) == len(ticks)
        assert np.isfinite(x).all() and np.isfinite(y).all()
        np.testing.assert_allclose(x, y, atol=1e-8, rtol=0)
        result[key] = dict(count=len(x), moon=float(np.sqrt(np.mean(np.square(x)))),
                           evo=float(np.sqrt(np.mean(np.square(y)))),
                           max_abs=float(np.max(np.abs(x-y))))
    return result


def pair(exe, folder):
    base = Path(__file__).resolve().parents[1]/"examples"
    subprocess.run([exe, "eval", "--config", base/"pair.json", "--out", folder], check=True)
    tracks = []
    ticks = None
    for side in ("reference", "estimate"):
        with (base/(side+".csv")).open() as f:
            rows = list(csv.DictReader(f))
        group = []
        for name in ("A", "B"):
            selected = [r for r in rows if r["robot_id"] == name]
            t = [int(r["t_ns"]) for r in selected]
            if ticks is not None:
                assert t == ticks
            ticks = t
            xyz = np.array([[float(r[k]) for k in "xyz"] for r in selected])
            group.append(matrices(xyz, Rotation.identity(len(t))))
        tracks.append(group)
    expected = {}
    shared = ape(*(np.concatenate(p) for p in tracks), align=True).reshape(2, -1)
    for i, name in enumerate(("A", "B")):
        expected["individual:"+name] = ape(*(p[i].copy() for p in tracks), align=True)
        expected["shared:"+name] = shared[i]
    results = compare(folder, ticks, expected)
    summary = json.loads((folder/"summary.json").read_text())
    spacing = summary["metrics"]["distance_abs:A|B"]["rmse"]
    np.testing.assert_allclose(spacing, .2, rtol=0, atol=1e-10)
    return dict(spacing_m=spacing, metrics=results)


def main(exe, cache, out):
    out.mkdir(parents=True)
    result = dict(evo=evo.__version__, pair=pair(exe, out/"pair"), miluv={})
    root = out/"miluv"
    miluv.main(exe, cache, root)
    full = {k: miluv.poses(p) for k, p in miluv.fetch(cache).items()}
    with (root/"reference.csv").open() as f:
        ticks = np.array([int(r["t_ns"]) for r in csv.DictReader(f) if r["robot_id"] == "ifo001"])
    for stride in (10, 20):
        expected = {}
        tracks = [{k: matrices(*miluv.resample(p[::s], ticks)) for k, p in full.items()}
                  for s in (1, stride)]
        for k in full:
            expected["raw:"+k] = ape(*(g[k] for g in tracks))
        for a, b in combinations(sorted(full), 2):
            rel = [np.linalg.inv(g[a]) @ g[b] for g in tracks]
            expected["relative_position_m:"+a+"|"+b] = ape(*rel)
            expected["relative_rotation_deg:"+a+"|"+b] = ape(*rel, angle=True)
        label = f"stride-{stride}"
        result["miluv"][label] = compare(root/label, ticks, expected)
    (out/"fleet.json").write_text(json.dumps(result, indent=2)+"\n")


if __name__ == "__main__":
    main(*map(Path, sys.argv[1:]))
