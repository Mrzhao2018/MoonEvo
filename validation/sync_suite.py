"""Isolate time association from SE(3) and input format conventions."""
import csv
import json
from pathlib import Path
import subprocess
import sys

import numpy as np
from evo.core.sync import matching_time_indices
from pose_suite import cases


def check(exe, folder, reference, estimate):
    folder.mkdir()
    origin = min(reference[0], estimate[0])
    # Work from the same loaded float timestamps on both sides. Remove the
    # epoch before rounding. Both matchers receive the same unique samples.
    ref, est = [np.rint((t-origin)*1e9).astype(np.int64) for t in (reference, estimate)]
    assert all(np.all(np.diff(t) >= 0) for t in (ref, est))
    r, x = np.unique(ref), np.unique(est)
    info = dict(duplicate_reference=len(ref)-len(r), duplicate_estimate=len(est)-len(x))
    a, b = matching_time_indices(x/1e9, r/1e9, max_diff=.01)
    pairs = set(zip(a, b))
    cfg = json.loads((Path(__file__).resolve().parents[1]/"examples/pair.json").read_text())
    cfg.update(alignment="none", tolerance_ns="10000000", max_span_ns="10000000")
    # MoonEvo anchors on its reference input. Put estimate ticks there to
    # query the same direction as evo. Coordinates are immaterial here.
    for side, times in (("reference", x), ("estimate", r)):
        path = folder/(side+".csv")
        path.write_text("t_ns,robot_id,x,y,z\n"+"".join(f"{t},A,0,0,0\n" for t in times))
    job = folder/"job.json"
    job.write_text(json.dumps(cfg))
    dest = folder/"run"
    subprocess.run([exe, "eval", "--config", job, "--out", dest], check=True)
    matched = set()
    with (dest/"samples.csv").open() as f:
        for row in csv.DictReader(f):
            if row["metric"] != "raw" or row["valid"] != "1":
                continue
            i, j = [int(v.split("#")[-1])-2 for v in row["source_lines"].split("|")]
            assert x[i] == int(row["t_ns"]) and abs(x[i]-r[j]) <= 10000000
            matched.add((i,j))
    assert len(matched) == len({j for _,j in matched})
    # The compatibility path chooses the shorter axis itself. Reverse the
    # file roles back to their original names, including equal-length ties.
    cfg["reference"], cfg["estimate"] = cfg["estimate"], cfg["reference"]
    other = folder/"compat.json"
    other.write_text(json.dumps(cfg))
    dest = folder/"compat"
    subprocess.run([exe, "eval", "--config", other, "--out", dest, "--evo-sync"], check=True)
    query_ref = len(r) < len(x)
    query, candidates = (r,x) if query_ref else (x,r)
    qi, ci = matching_time_indices(query/1e9, candidates/1e9, max_diff=.01)
    observed = []
    with (dest/"samples.csv").open() as f:
        for row in csv.DictReader(f):
            if row["metric"] == "raw":
                assert row["valid"] == "1"
                i, j = [int(v.split("#")[-1])-2 for v in row["source_lines"].split("|")]
                observed.append((i,j) if query_ref else (j,i))
                assert int(row["t_ns"]) == query[observed[-1][0]]
    assert observed == list(zip(qi,ci)), folder
    diag = json.loads((dest/"summary.json").read_text(encoding="utf8"))["sync"]
    assert sum(d["reused"] for d in diag.values()) == len(ci)-len(set(ci))
    info.update(moon=len(matched), evo=len(pairs), common=len(matched & pairs),
                reused_by_evo=len(b)-len(set(b)))
    return info


def main(exe, cache, out):
    cache.mkdir(parents=True, exist_ok=True)
    out.mkdir(parents=True)
    results = {k: check(exe, out/k, r.timestamps, x.timestamps)
               for k,r,x in cases(cache) if not k.startswith("KITTI")}
    results["collision"] = check(exe, out/"collision", np.array([0., .1, .2]),
                                 np.array([.001, .003, .1, .2]))
    assert results["collision"]["moon"] == 3 and results["collision"]["evo"] == 4
    check(exe, out/"reuse", np.array([0., .1, .2, .3, .4]),
          np.array([.001, .003, .1, .2]))
    (out/"sync.json").write_text(json.dumps(results, indent=2)+"\n")
    print(results)


if __name__ == "__main__":
    main(*map(Path, sys.argv[1:]))
