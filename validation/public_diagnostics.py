"""Check advisory scope and evidence on complete, checksum-pinned public inputs."""
from bisect import bisect_left
from collections import Counter
from decimal import Decimal
from itertools import pairwise
import json
from pathlib import Path
from statistics import median_low
import subprocess
import sys

from public_data import REV, obtain
from tum_benchmark import fetch

TOL = 10_000_000


def cases(cache):
    for name, truth, estimate, mono in [
        ("fr1_xyz", "freiburg1_xyz-groundtruth", "freiburg1_xyz-rgbdslam", "freiburg1_xyz-ORB_kf_mono.txt"),
        ("fr2_desk", "fr2_desk_groundtruth", "fr2_desk_ORB", "fr2_desk_ORB_kf_mono.txt"),
    ]:
        reference = fetch(cache, truth)
        yield name, reference, fetch(cache, estimate)
        yield name + "_mono", reference, obtain(cache, mono)
    yield "EuRoC_V102", obtain(cache, "V102_groundtruth.csv"), obtain(cache, "V102.txt")
    for method in ("ORB", "SPTAM"):
        yield "KITTI_00_" + method, obtain(cache, "KITTI_00_gt.txt"), obtain(cache, f"KITTI_00_{method}.txt")


def prepare(source, target, config):
    # Preserve the original epochs. Converting to binary64 first can turn
    # intervals exactly on the 3-period boundary into false long gaps.
    fmt = "kitti" if source.name.startswith("KITTI") else "euroc" if source.suffix == ".csv" else "tum"
    config.update(id="A", source=source.stem, format=fmt, path=target.name)
    ticks, rows = [], []
    duplicates = 0
    for line in source.read_text(encoding="utf8").splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if fmt == "tum":
            timestamp, pose = line.split(maxsplit=1)
            t = round(Decimal(timestamp) * 10**9)
            if ticks and ticks[-1] == t:
                duplicates += 1
                continue
            line = f"{t // 10**9}.{t % 10**9:09d} {pose}"
        elif fmt == "euroc":
            t = int(line.split(",")[0])
        else:
            t = len(ticks) * 100_000_000
        assert not ticks or ticks[-1] < t, source
        ticks.append(t)
        rows.append(line)
    assert duplicates == {"V102.txt": 4, "fr2_desk_groundtruth.txt": 1}.get(source.name, 0)
    target.write_text("\n".join(rows) + "\n", encoding="utf8")
    return ticks


def associate(query, candidates, reuse):
    """Independent integer nearest-neighbour search, earliest tie first."""
    start, matched, misses = 0, [], []
    for t in query:
        j = bisect_left(candidates, t, lo=start)
        choices = range(max(j-1, start), min(j+1, len(candidates)))
        i = min(choices, key=lambda k: abs(candidates[k]-t), default=None)
        if i is None or abs(candidates[i]-t) > TOL:
            misses.append(t)
        else:
            matched.append(i)
            if not reuse:
                start = i+1
    return matched, misses


def verify(summary, r, x, evo, kitti):
    quality = summary["quality"]
    assert quality["nominal_time"] == kitti
    row = quality["robots"]["A"]
    notes = row["advice"]
    expected = []

    def expect(code, scope="input", level="warning"):
        expected.append((code, scope, level))

    for key, label, times in (("reference", "参考", r), ("estimate", "估计", x)):
        axis = row[key]
        steps = [b-a for a, b in pairwise(times)]
        period = median_low(steps)
        gaps = sum(dt > 3*period for dt in steps)
        assert (axis["count"], axis["first_ns"], axis["last_ns"]) == (len(times), str(times[0]), str(times[-1]))
        assert (axis["period_ns"], axis["long_gaps"], axis["max_gap_ns"]) == (str(period), gaps, str(max(steps)))
        if gaps:
            expect("long_gaps")
            assert any(n["code"] == "long_gaps" and f"{label}轨迹有 {gaps} 处" in n["evidence"] for n in notes)
    overlap = min(r[-1], x[-1])-max(r[0], x[0])
    assert int(row["overlap_ns"]) == overlap > 0
    if kitti:
        expect("nominal_time", level="info")
    elif (r[0], r[-1]) != (x[0], x[-1]):
        expect("partial_overlap", level="info")

    # In these five timestamped pairs the estimate is always shorter.
    assert len(x) <= len(r)
    query, candidates = (x, r) if evo else (r, x)
    matched, misses = associate(query, candidates, evo)
    valid = len(matched)
    assert summary["frames"] == (valid if evo else len(r))
    assert summary["metrics"]["raw:A"]["valid"] == valid
    assert summary["sync"]["est:A"]["unmatched_axis"] == len(misses)
    result = dict(valid=valid, unmatched=len(misses))
    by_code = {n["code"]: n for n in notes}
    if evo:
        before = sum(t < r[0] for t in misses)
        after = sum(t > r[-1] for t in misses)
        where = dict(before=before, inside=len(misses)-before-after, after=after)
        for side in summary["sync"].values():
            assert side["unmatched_by_range"] == where
        result.update(where)
        if misses:
            expect("evo_unmatched", "sync")
            evidence = by_code["evo_unmatched"]["evidence"]
            for key, label in (("before", "早于参考起点"), ("inside", "在参考时间范围内"), ("after", "晚于参考终点")):
                if where[key]:
                    assert f"{label} {where[key]} 个" in evidence
                else:
                    assert label not in evidence
        if len(set(matched)) < valid:
            expect("evo_reuse", "sync")
    elif misses:
        expect("unmatched_axis", "sync")
        expect("missing_observations", "evaluation")
        assert f"至少有 {len(r)-len(x)} 个时刻" in by_code["unmatched_axis"]["suggestion"]
        assert f"{len(misses)} 个时刻未配到估计样本" in by_code["missing_observations"]["evidence"]
    actual = [(n["code"], n["scope"], n["level"]) for n in notes]
    assert Counter(actual) == Counter(expected), (actual, expected)
    return result


def main(exe, cache, out):
    cache.mkdir(parents=True, exist_ok=True)
    out.mkdir(parents=True)
    results = {}
    for name, ref, est in cases(cache):
        folder = out/name
        folder.mkdir()
        cfg = json.loads((Path(__file__).resolve().parents[1]/"examples/pair.json").read_text())
        cfg.update(alignment="none", tolerance_ns=str(TOL), max_span_ns=str(TOL))
        r = prepare(ref, folder/"reference.txt", cfg["reference"][0])
        x = prepare(est, folder/"estimate.txt", cfg["estimate"][0])
        job = folder/"job.json"
        job.write_text(json.dumps(cfg), encoding="utf8")
        result = results[name] = dict(reference=len(r), estimate=len(x))
        kitti = name.startswith("KITTI")
        for mode in (["ordered"] if kitti else ["ordered", "evo"]):
            dest = folder/mode
            cmd = [exe, "eval", "--config", job, "--out", dest, "--no-samples"]
            if mode == "evo":
                cmd.append("--evo-sync")
            subprocess.run(cmd, check=True)
            summary = json.loads((dest/"summary.json").read_text(encoding="utf8"))
            result[mode] = verify(summary, r, x, mode == "evo", kitti)
            row = summary["quality"]["robots"]["A"]
            result["long_gaps"] = [row[side]["long_gaps"] for side in ("reference", "estimate")]
            md = (dest/"report.md").read_text(encoding="utf8")
            assert all(n["evidence"] in md and n["suggestion"] in md for n in row["advice"])
        print(name, result, flush=True)
    (out/"diagnostics.json").write_text(json.dumps(dict(revision=REV, cases=results), indent=2)+"\n")


if __name__ == "__main__":
    main(*map(Path, sys.argv[1:]))
