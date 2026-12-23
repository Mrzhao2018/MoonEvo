"""Independent NumPy and evo comparisons. No network or flight log required."""
import csv
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

import evo
from evo.core import metrics
from evo.core.trajectory import PosePath3D
import numpy as np
from scipy.spatial.transform import Rotation, Slerp

exe = Path(sys.argv[1]).resolve()
flight = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else None
maxima = {}


def compare(label, actual, expected):
    a, b = np.asarray(actual), np.asarray(expected)
    np.testing.assert_allclose(a, b, atol=1e-8, rtol=1e-8)
    maxima[label] = max(maxima.get(label, 0), float(np.max(np.abs(a - b))))


def run(*args, status=0):
    r = subprocess.run([exe, *args], capture_output=True)
    assert r.returncode == status, (args, r.returncode, r.stdout, r.stderr)


def read(path):
    with path.open(encoding="utf8", newline="") as stream:
        return list(csv.DictReader(stream))


def load(folder):
    ET.parse(folder / "overview.svg")
    s = json.loads((folder / "summary.json").read_text(encoding="utf8"))
    assert s["alignment"] == json.loads((folder / "alignment.json").read_text(encoding="utf8"))
    data = {}
    for x in read(folder / "samples.csv"):
        k = x["metric"] + ":" + x["id"]
        if x["valid"] == "1":
            data.setdefault(k, []).append(float(x["value"]))
        else:
            assert x["reason"] and not x["value"]
    for k, vals in data.items():
        a = np.asarray(vals)
        m = s["metrics"][k]
        assert m["valid"] == len(a)
        compare("statistics", [m[j] for j in ("mean", "rmse", "median", "p95", "maximum")],
                [a.mean(), np.sqrt(np.mean(a*a)), np.median(a), np.quantile(a, .95), a.max()])
    return s, data


def random_tum(tmp, cfg):
    rng = np.random.default_rng(20261223)
    ref = rng.normal(size=(65, 3))
    est = Rotation.from_rotvec([.2, -.8, 1.4]).apply(ref) + [2, 3, -4] + rng.normal(0, .01, ref.shape)
    paths = []
    for key, pos in (("reference", ref), ("estimate", est)):
        q = Rotation.random(len(pos), random_state=rng).as_quat()
        paths.append(PosePath3D(positions_xyz=pos, orientations_quat_wxyz=q[:, [3, 0, 1, 2]]))
        name = key + ".tum"
        cfg[key][0].update(format="tum", id="A", path=name)
        with (tmp / name).open("w") as stream:
            stream.write("# decimal seconds, xyzw\n\n")
            for i, row in enumerate(np.c_[pos, q]):
                stream.write(f"1700000000.{i:09d}  " + " ".join(map(str, row)) + "\n")
    cfg["step"] = 3
    job = tmp / "job.json"
    job.write_text(json.dumps(cfg))
    run("eval", "--config", job, "--out", tmp / "random")
    s, data = load(tmp / "random")
    for k, metric in (("raw:A", metrics.APE(metrics.PoseRelation.translation_part)),
                      ("rpe:A", metrics.RPE(delta=3, all_pairs=True))):
        metric.process_data(tuple(paths))
        compare("evo " + k, data[k], metric.error)
    u, _, vt = np.linalg.svd((est-est.mean(0)).T @ (ref-ref.mean(0)))
    rot = vt.T @ np.diag([1, 1, np.linalg.det(vt.T @ u.T)]) @ u.T
    tr = ref.mean(0) - rot @ est.mean(0)
    fit = s["alignment"]["transforms"]["shared"]
    compare("rotation", [[p[c] for c in "xyz"] for p in fit["r"]], rot)
    compare("translation", [fit["t"][c] for c in "xyz"], tr)
    compare("aligned", data["shared:A"], np.linalg.norm(est @ rot.T + tr - ref, axis=1))
    cfg["step"] = 0
    job.write_text(json.dumps(cfg))
    run("eval", "--config", job, "--out", tmp / "bad", status=2)
    cfg["step"] = 1
    job.write_text(json.dumps(cfg))
    (tmp / "reference.tum").write_text("1 0 0 0 0 0 0 0\n")
    run("eval", "--config", job, "--out", tmp / "bad", status=1)


def formation(folder, source=None):
    s, data = load(folder)
    cfg = s["config"]
    leaders = cfg["leaders"]
    q = {k: np.array([p[c] for c in "xyz"] + [1.]) for k, p in cfg["template"].items()}
    points = {}
    for row in read(source / "measured.csv" if source else folder / "estimate.csv"):
        points.setdefault(row["t_ns"], {})[row["robot_id"]] = [float(row[k]) for k in "xyz"]
    x = np.array([q[k] for k in leaders])
    residuals = {k: [] for k in q if k not in leaders}
    for row in s["shapes"]:
        p = points[row["t_ns"]]
        shape = row["actual"]
        if not all(k in p for k in leaders):
            assert shape is None
            continue
        fit = np.linalg.solve(x, np.array([p[k] for k in leaders]))
        a = fit[:3].T
        compare("affine", [[r[k] for k in "xyz"] for r in shape["a"]], a)
        compare("offset", [shape["b"][k] for k in "xyz"], fit[3])
        compare("singular values", shape["sigma"], np.linalg.svd(a, compute_uv=False))
        compare("det", shape["determinant"], np.linalg.det(a))
        for k in residuals:
            residuals[k].append(np.linalg.norm(q[k] @ fit - p[k]))
    for k, vals in residuals.items():
        compare("holdout", data["holdout:" + k], vals)
    if source:
        base = json.loads((source / "validation.json").read_text())
        for k, v in base["tracking_rmse_m"].items():
            compare("flight tracking", s["metrics"]["raw:"+k]["rmse"], v)
        for file in ["leader_plan.csv", "follower_command.csv"]:
            for row in read(source / file):
                p = points[row["t_ns"]][row["robot_id"]]
                ref = [float(row[k]) for k in "xyz"]
                i = times[row["t_ns"]]
                compare("flight samples", data["raw:"+row["robot_id"]][i], np.linalg.norm(np.subtract(p, ref)))
        flagged = {x["t_ns"] for x in read(source / "checks.csv") if x["robot_id"] == "7"}
        errors = np.array(data["raw:7"])
        keep = [t not in flagged for t in times]
        assert s["metrics"]["unflagged:7"]["valid"] == sum(keep)
        compare("fallback", s["metrics"]["unflagged:7"]["rmse"], np.sqrt(np.mean(errors[keep]**2)))
        peak = read(source / "trace.csv")[int(errors.argmax())]
        assert s["peaks"]["raw:7"]["first_jsonl_line"] == int(peak["jsonl_line"])
        track = [p["7"] for p in points.values()]
        assert s["repeats"].get("7", 0) == sum(a == b for a,b in zip(track,track[1:]))
        assert s["metrics"]["rpe:7"]["rmse"] is None
    else:
        assert s["leader_gaps"] == [dict(start_ns="17000000000", end_ns="18000000000")]
        assert s["peaks"]["holdout:9"]["first_ns"] == "5000000000"
        assert s["peaks"]["holdout:9"]["last_ns"] == "6950000000"
        for k in q:
            compare("height", data["dz:"+k][160:240], .12)
        for row in s["shapes"][240:320]:
            assert row["actual"]["rank"] == 2 and row["actual"]["condition"] is None
            assert row["target"]["rank"] == 3


with tempfile.TemporaryDirectory() as work:
    tmp = Path(work)
    # Full has a 1 m outlier at the only time missing in Partial.
    sample = Path(__file__).resolve().parents[1] / "examples/tracks"
    def evaluate_tracks(mode, *extra):
        cfg = json.loads((sample / "job.json").read_text())
        cfg["alignment"] = mode
        for item in [cfg["reference"], *cfg["estimates"]]:
            (tmp / item["path"]).write_bytes((sample / item["path"]).read_bytes())
        job = tmp / "tracks.json"
        job.write_text(json.dumps(cfg), encoding="utf-8-sig")
        dest = tmp / ("tracks-" + mode)
        run("compare-tracks", "--config", job, "--out", dest, *extra)
        report = json.loads((dest/"tracks.json").read_text(encoding="utf8"))
        for row in read(dest / "scores.csv"):
            score = report["metrics"][row["metric"]]["runs"][int(row["algorithm_index"])]
            assert row["label"] == score["label"]
            assert int(row["common_count"]) == score["common"]["valid"]
            assert float(row["common_rmse"]) == score["common"]["rmse"]
        return report

    rigid = evaluate_tracks("se3")
    assert len(rigid["fit_times_ns"]) == 6
    a, b = rigid["metrics"]["ape_m"]["runs"]
    compare("full track", a["available"]["rmse"], 1/np.sqrt(7))
    compare("common track", a["common"]["rmse"], 0)
    assert b["coverage"] == 6/7 and b["common"]["rmse"] > 1
    assert rigid["metrics"]["rpe_m"]["common_indices"] == [1, 2, 5, 6]
    sim = evaluate_tracks("sim3")
    compare("track scale", sim["transforms"][1]["scale"], .5)
    compare("scaled delta", sim["metrics"]["scaled_rpe_m"]["runs"][1]["common"]["rmse"], 0)
    filled = evaluate_tracks("none", "--interpolate-ns", "2000000000")
    assert filled["metrics"]["raw_m"]["runs"][1]["coverage"] == 1
    run("demo", "pair", "--out", tmp / "pair")
    run("demo", "pair", "--out", tmp / "pair", status=2)
    s, data = load(tmp / "pair")
    dashed = [p for p in ET.parse(tmp / "pair/overview.svg").iter("{http://www.w3.org/2000/svg}path")
              if p.get("stroke-dasharray") and p.get("d")]
    assert len(dashed) == 5, "expected four reference trajectories and one spacing curve"
    for key, val in {"distance:A|B": .2, "individual:A": 0., "shared:A": .1, "rpe:A": 0.}.items():
        compare("pair", data[key], val)
    html = (tmp / "pair/studio.html").read_text(encoding="utf8")
    replay = json.JSONDecoder().raw_decode(html.split("const d=", 1)[1])[0]
    assert replay["rows"][0] == [2, 3] and replay["rows"][-1] == [402, 403]
    assert len(replay["time"]) == 201 and replay["time"][-1] == 10
    assert np.shape(replay["rawA"]) == (201, 3)
    compare("studio altitude", np.array(replay["rawA"])[:,2], .2*np.sin(2*np.array(replay["time"])))
    compare("studio spacing", np.subtract(replay["measured"], replay["target"]), data["distance:A|B"])
    compare("studio shared", replay["rmse"]["shared"], .1)
    compare("studio individual", replay["individualA"], replay["refA"])
    # Map-coordinate fits on oblique planes and in 3D, with BOM-prefixed input.
    projected = tmp / "projected"
    projected.mkdir()
    rng_map = np.random.default_rng(912)
    cfg_map = dict(s["config"], alignment="shared")
    job_map = projected / "pair.json"
    job_map.write_text(json.dumps(cfg_map), encoding="utf-8-sig")
    for rank in (2, 3):
        x = rng_map.normal(size=(100, 3))
        if rank == 2:
            x[:, 2] = 0
        x = Rotation.random(random_state=rng_map).apply(x)
        rotation = Rotation.random(random_state=rng_map)
        y = rotation.apply(x) + [500000., 4000000.2, 20.]
        x += [500000., 4000000.1, 10.]
        for name, points in (("reference", y), ("estimate", x)):
            with (projected / (name + ".csv")).open("w", encoding="utf-8-sig", newline="") as stream:
                writer = csv.writer(stream)
                writer.writerow("t_ns,robot_id,x,y,z".split(","))
                writer.writerows((i, "A", *point) for i, point in enumerate(points))
        out_map = projected / str(rank)
        run("eval", "--config", job_map, "--out", out_map)
        summary, values = load(out_map)
        fit = summary["alignment"]["transforms"]["shared"]
        assert fit["rank"] == rank
        compare("map rotation", [[v[k] for k in "xyz"] for v in fit["r"]], rotation.as_matrix())
        compare("map residual", values["shared:A"], 0.)
    random_tum(tmp, s["config"])
    run("demo", "tetra", "--out", tmp / "tetra")
    formation(tmp / "tetra")
    def replay_data(folder):
        page = (folder / "studio.html").read_text(encoding="utf8")
        return json.JSONDecoder().raw_decode(page.split("const d=",1)[1])[0]
    run("demo", "direction", "--out", tmp / "direction")
    direction = replay_data(tmp / "direction")
    _, samples = load(tmp / "direction")
    compare("direction range", direction["measured"], np.ones(201))
    compare("direction position", samples["relative_position_m:A|B"][120:], np.sqrt(2))
    compare("direction rotation", samples["relative_rotation_deg:A|B"][120:], 90)
    compare("reverse observer", [p["position"] for p in direction["B|A"]], np.zeros(201))
    compare("matrix data", [p["position"] for p in direction["A|B"]], samples["relative_position_m:A|B"])
    fleet = replay_data(tmp / "tetra")
    assert len(fleet["time"]) == 400 and len(fleet["ids"]) == 10
    assert fleet["raw4"][340:360] == [None]*20 and fleet["rows"][359][3] is None
    assert fleet["raw4"][360] and fleet["raw7"][341]
    assert fleet["leaders"] == ["1","4","7","8"]
    assert len(set(fleet["ids"]) - set(fleet["leaders"])) == 6
    compare("studio raw", fleet["raw:9"][100:140], .12)
    compare("studio holdout", fleet["holdout:9"][100:140], .12)
    assert fleet["holdout:9"][340:360] == [None]*20 and fleet["raw:9"][341] == 0
    assert "holdout:1" not in fleet
    a = np.array([x if x is not None else -1 for x in fleet["holdout:9"]])
    peaks = np.flatnonzero(np.isclose(a, a.max(), atol=1e-12))
    assert [fleet["time"][i] for i in (peaks[0], peaks[-1])] == [5.0, 6.95]
    assert fleet["actual_rank"][240:320] == [2]*80 and fleet["target_rank"][240:320] == [3]*80
    compare("studio collapsed volume",fleet["actual_volume"][240:320],0.)
    assert fleet["actual_sigma3"][345] is None
    from itertools import combinations
    for i, n in enumerate(fleet["nearest"]):
        pts = {k:fleet["raw"+k][i] for k in fleet["ids"] if fleet["raw"+k][i]}
        gaps = [np.linalg.norm(np.subtract(a,b)) for a,b in combinations(pts.values(),2)]
        assert len(gaps) == n["valid"]
        compare("studio nearest", n["distance"], min(gaps))
        compare("studio pair IDs", np.linalg.norm(np.subtract(pts[n["a"]],pts[n["b"]])), min(gaps))
    # Independent directed body-frame checks, including arbitrary attitudes.
    cfg = json.loads((tmp / "pair/config.json").read_text())
    rng = np.random.default_rng(303)
    vectors, turns = [], []
    for side in ("reference", "estimate"):
        positions = rng.normal(size=(32, 2, 3))
        rotations = Rotation.random(64, random_state=rng)
        a, b = rotations[::2], rotations[1::2]
        vectors.append(a.inv().apply(positions[:, 1] - positions[:, 0]))
        turns.append(a.inv() * b)
        with (tmp / (side + ".csv")).open("w", newline="") as stream:
            writer = csv.writer(stream)
            writer.writerow("t_ns,robot_id,x,y,z,qx,qy,qz,qw".split(","))
            for i, q in enumerate(rotations.as_quat()):
                writer.writerow([i//2, "AB"[i%2], *positions[i//2, i%2], *q])
    (tmp / "body.json").write_text(json.dumps(cfg))
    run("eval", "--config", tmp / "body.json", "--out", tmp / "body")
    _, body = load(tmp / "body")
    compare("relative position", body["relative_position_m:A|B"], np.linalg.norm(vectors[1]-vectors[0], axis=1))
    compare("relative rotation", body["relative_rotation_deg:A|B"], np.degrees((turns[0].inv()*turns[1]).magnitude()))

    run("compare", "--out", tmp / "body_compare", tmp / "body", tmp / "body")
    paired = json.loads((tmp / "body_compare/comparison.json").read_text())
    assert len(paired["pair_rows"]) == 2
    for row in paired["pair_rows"]:
        key = row["metric"]
        angular = key.startswith("relative_rotation_deg:")
        assert row["unit"] == ("deg" if angular else "m")
        assert row["common"] == 32
        assert (row["runs"][0]["rmse_m"] is None) == angular
        expected = np.sqrt(np.mean(np.square(body[key])))
        compare("pair comparison", row["runs"][0]["rmse"], expected)
        compare("pair aggregate", paired["aggregates"][key.split(":")[0]][1]["equal_samples"], expected)

    # Compare interpolated body attitude to SciPy on irregular rotations.
    axis = np.arange(0, 61, 4)
    seq = Rotation.random(len(axis), random_state=rng)
    truth = Slerp(axis, seq)(np.arange(61)).as_quat()
    for side, ticks in (("reference", range(61)), ("estimate", axis)):
        with (tmp / (side + ".csv")).open("w", newline="") as stream:
            writer = csv.writer(stream)
            writer.writerow("t_ns,robot_id,x,y,z,qx,qy,qz,qw".split(","))
            for t in ticks:
                writer.writerow([t, "A", 0, 0, 0, 0, 0, 0, 1])
                writer.writerow([t, "B", t, 0, 0, *truth[t]])
    run("eval", "--config", tmp / "body.json", "--out", tmp / "interp", "--interpolate-ns", "4")
    report, values = load(tmp / "interp")
    compare("slerp", values["relative_rotation_deg:A|B"], np.zeros(61))
    assert report["sync"]["est:B"]["interpolated"] == 45
    assert report["sync"]["est:B"]["audit"][0]["weight"] == .25

    run("scan", "--config", tmp / "body.json", "--out", tmp / "scan",
        "--offsets-ns", "-1,0,1", "--interpolate-ns", "4")
    scan = json.loads((tmp / "scan/scan.json").read_text())["scans"]["B"]
    assert scan["common"] == 59
    compare("scan", [x["common_rmse_m"] for x in scan["rows"]], [1, 0, 1])
    assert [x["valid"] for x in scan["rows"]] == [60, 61, 60]

    # Compare only identical anchor timestamps with valid samples on every side.
    config = json.loads((tmp / "tetra/config.json").read_text())
    config["estimate"][0]["path"] = "reference.csv"
    config["eval_ns"] = ["16000000000","19000000000"]
    job = tmp / "tetra/partial.json"
    job.write_text(json.dumps(config))
    run("eval", "--config", job, "--out", tmp / "partial")
    run("compare","--out",tmp / "results", tmp / "tetra",tmp / "partial")
    comparison = json.loads((tmp/"results/comparison.json").read_text())
    matched = {row["metric"]:row for row in comparison["rows"]}
    assert matched["raw:1"]["common"] == 60 and matched["raw:4"]["common"] == 40
    assert matched["holdout:9"]["common"] == 40
    assert [x["available"] for x in matched["holdout:9"]["runs"]] == [380,60]
    assert matched["raw:1"]["runs"][1]["rmse_m"] == 0
    group = comparison["aggregates"]["raw"][0]
    entries = [row for k,row in matched.items() if k.startswith("raw:")]
    assert group["samples"] == 580 and group["series"] == 10
    squared = [e["runs"][0]["rmse_m"]**2 for e in entries]
    compare("equal series", group["equal_series"], np.sqrt(np.mean(squared)))
    compare("equal samples", group["equal_samples"], np.sqrt(np.average(squared, weights=[e["common"] for e in entries])))
    # Include nonzero errors with unequal counts to distinguish weightings.
    run("compare", "--out", tmp / "weighted", tmp / "tetra", tmp / "tetra")
    full = json.loads((tmp / "weighted/comparison.json").read_text())
    full_rows = [r for r in full["rows"] if r["metric"].startswith("raw:")]
    sq = [r["runs"][0]["rmse_m"]**2 for r in full_rows]
    agg = full["aggregates"]["raw"][0]
    assert abs(agg["equal_series"]-agg["equal_samples"]) > 1e-5
    compare("series weighted", agg["equal_series"], np.sqrt(np.mean(sq)))
    compare("sample weighted", agg["equal_samples"], np.sqrt(np.average(sq, weights=[r["common"] for r in full_rows])))
    row = matched["raw:4"]
    assert [p["frames"] for p in row["common_segments"]] == [20, 20]
    assert row["union_frames"] == 400
    first, second = row["runs"]
    assert first["coverage"] == .95 and first["longest_invalid_frames"] == 20
    assert first["invalid_reasons"] == {"missing_or_span": 20}
    assert second["invalid"] == 0 and second["common_fraction"] == 40/60
    config["eval_ns"] = ["0","1000000000"]
    job.write_text(json.dumps(config))
    run("eval","--config",job,"--out",tmp/"early")
    run("compare","--out",tmp/"disjoint",tmp/"tetra",tmp/"partial",tmp/"early")
    disjoint = json.loads((tmp/"disjoint/comparison.json").read_text())
    assert all(a["equal_series"] is None and a["equal_samples"] is None
               for group in disjoint["aggregates"].values() for a in group)
    for row in disjoint["rows"]:
        assert row["common_segments"] == []
        assert row["common"] == 0 and all(x["rmse_m"] is None for x in row["runs"])
    run("compare","--out",tmp/"mismatch",tmp/"tetra",tmp/"pair",status=1)
    if flight:
        run("flight", "--data", flight, "--out", tmp / "flight")
        private = replay_data(tmp / "flight")
        i = int(np.argmax(private["raw:7"]))
        assert private["original"][i] == int(read(flight / "trace.csv")[i]["jsonl_line"])
        times = {r["t_ns"]: i for i, r in enumerate(read(flight / "trace.csv"))}
        formation(tmp / "flight", flight)
print("numpy", np.__version__, "evo", evo.__version__, "seed 20261223")
print(json.dumps(maxima, indent=2))
