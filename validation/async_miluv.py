"""Inject known timing shifts into public motion capture, without a flight log."""
import json
from pathlib import Path
import subprocess
import sys

import numpy as np
from miluv import check_advice, poses, resample, write_csv
from miluv_fetch import fetch


def main(exe, cache, out):
    tracks = {k: poses(p) for k, p in fetch(cache).items()}
    out.mkdir(parents=True)
    cfg = json.loads((Path(__file__).parents[1]/"examples/pair.json").read_text())
    cfg.update(anchor="ifo001", alignment="none", tolerance_ns="12000000",
               max_span_ns="12000000")
    for side in ("reference", "estimate"):
        cfg[side][0].update(frame="mocap", clock="miluv", source="MILUV_"+side)
    ticks = np.arange(16000, 44000, 50, dtype=np.int64)
    ref = (ticks + np.resize([0, 2, 2, 0, 0], len(ticks))) * 1_000_000
    obs = ref + np.resize([6, 7, 8, 9, 8], len(ref)) * 1_000_000
    keep = (ticks < 39500) | (ticks >= 40000)
    missing = np.count_nonzero(~keep)
    assert missing == 10

    def stream(t, delay=0):
        result = {}
        for name, track in tracks.items():
            p, rot = resample(track, t-delay*1_000_000)
            result[name] = np.c_[t, p, rot.as_quat()]
        return result

    write_csv(out/"reference.csv", stream(ref))
    results = []
    for delay in [-200, 0, 350]:
        name = f"delay-{delay}"
        cfg["estimate"][0]["path"] = name+".csv"
        write_csv(out/(name+".csv"), stream(obs[keep], delay))
        job = out/(name+".json")
        job.write_text(json.dumps(cfg, indent=2))
        subprocess.run([exe, "eval", "--config", job, "--out", out/name], check=True)
        summary = json.loads((out/name/"summary.json").read_text(encoding="utf8"))
        assert summary["complete"] == int(sum(keep))
        gaps = [e for e in summary["events"] if e["kind"] == "missing"]
        assert len(gaps) == 3 and all((e["first"], e["last"]) == (470, 479) for e in gaps)
        for robot, control in summary["control"].items():
            assert summary["sync"]["reference:"+robot]["unmatched_axis"] == 0
            assert summary["sync"]["est:"+robot]["unmatched_axis"] == missing
            quality = summary["quality"]["robots"][robot]
            assert int(quality["estimate"]["max_gap_ns"]) == np.diff(obs[keep]).max()
            check_advice(quality["advice"], [
                ("long_gaps", "input", "warning", "估计轨迹有 1 处"),
                ("unmatched_axis", "sync", "warning", f"估计轨迹有 {missing} 个"),
                ("missing_observations", "evaluation", "warning", f"有 {missing} 个时刻未配到估计样本"),
                ("partial_overlap", "input", "info", "共同覆盖"),
            ])
            s = control["sampling"]
            assert s["segments"] == 2 and s["first"] == 0 and s["last"] == 469
            assert s["paired"] == 550 and s["period_ns"] == "50000000"
            for axis, response in control["axes"].items():
                lag = response["lag"]
                if lag:
                    assert lag["to"] <= 469 and lag["support"] >= 6
                results.append(dict(delay_ms=delay, robot=robot, axis=axis,
                    measured_ms=round(lag["seconds"]*1000) if lag else None))
    (out/"validation.json").write_text(json.dumps(results, indent=2))
    for delay in [-200, 0, 350]:
        group = [r["measured_ms"] for r in results if r["delay_ms"] == delay]
        reported = [x for x in group if x is not None]
        print(delay, group)
        assert len(group) == 9 and len(reported) >= 8
        assert all(abs(x-delay) <= 50 for x in reported)


if __name__ == "__main__":
    main(*map(Path, sys.argv[1:]))
