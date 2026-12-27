"""Compare v1.0.0 with a candidate using both readers on each mixed pair."""
import json
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory


def check(old, new, root):
    assert subprocess.check_output([old, "--version"], text=True).strip() == "1.0.0"
    version = subprocess.check_output([new, "--version"], text=True).strip()
    assert subprocess.check_output([old, "--help"]) == subprocess.check_output([new, "--help"])
    examples = Path(__file__).resolve().parents[1]/"examples"
    pair = examples/"pair.json"
    tracks = json.loads((examples/"tracks/job.json").read_bytes())
    cfg = json.loads(pair.read_bytes())
    truth, estimate = tracks["reference"], tracks["estimates"][1]
    for stream in (truth, estimate):
        shutil.copyfile(examples/"tracks"/stream["path"], root/stream["path"])
    cfg.update(reference=[truth], estimate=[estimate], alignment="none",
               tolerance_ns="10000000", max_span_ns="10000000")
    tum = root/"tum.json"
    tum.write_text(json.dumps(cfg), encoding="utf8")
    jobs = {demo: ["demo", demo] for demo in ("pair", "tetra", "timing", "direction")}
    jobs.update(csv=["eval", "--config", pair],
                csv_interp=["eval", "--config", pair, "--interpolate-ns", "300000000"],
                tum=["eval", "--config", tum, "--rotation"],
                tum_interp=["eval", "--config", tum, "--rotation", "--interpolate-ns", "3000000000"],
                tum_evo=["eval", "--config", tum, "--rotation", "--evo-sync"])
    for label, args in jobs.items():
        inputs, comparisons = [], []
        for name, exe in [("v1", old), ("candidate", new)]:
            dest = root/(name+"_"+label)
            subprocess.run([exe, *args[:3], "--out", dest, *args[3:]], check=True)
            inputs.append(dest)
        before, after = (json.loads((d/"summary.json").read_bytes()) for d in inputs)
        assert before.pop("version") == "1.0.0"
        assert after.pop("version") == version
        assert before["schema_version"] == after["schema_version"] == 1
        assert after.pop("quality")["robots"]
        for side in after["sync"].values():
            if side.get("method") == "evo_nearest":
                assert sum(side.pop("unmatched_by_range").values()) == side["unmatched_axis"]
        assert before == after, label
        for file in ("samples.csv", "events.csv"):
            assert (inputs[0]/file).read_bytes() == (inputs[1]/file).read_bytes(), (label, file)
        for reader, exe in enumerate((old, new)):
            dest = root/f"compare_{reader}_{label}"
            subprocess.run([exe, "compare", "--out", dest, *inputs], check=True)
            comparisons.append((dest/"comparison.json").read_bytes())
        assert comparisons[0] == comparisons[1], label
        print(label, "mixed reports verified")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("usage: release_compat.py V1_CLI CANDIDATE_CLI")
    with TemporaryDirectory() as temp:
        check(Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve(), Path(temp))
