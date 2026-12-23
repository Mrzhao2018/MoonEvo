"""Compare old/new Windows release builds on an existing evo_perf dataset."""
import csv
import filecmp
import json
from pathlib import Path
from statistics import median
import sys

from evo_perf import measure


def csv_fixture(source, folder):
    folder.mkdir()
    config = json.loads((source / "job.json").read_text(encoding="utf8"))
    for side in ("reference", "estimate"):
        name = side + ".csv"
        config[side][0].update(path=name, format="csv", id="")
        with (source / (side + ".tum")).open() as rows, (folder / name).open("w") as dest:
            dest.write("t_ns,robot_id,x,y,z,qx,qy,qz,qw\n")
            for row in rows:
                t, *pose = row.split()
                whole, fraction = t.split(".")
                assert whole.isdigit() and len(fraction) == 9 and fraction.isdigit()
                dest.write(f"{int(whole + fraction)},A,{','.join(pose)}\n")
    (folder / "job.json").write_text(json.dumps(config), encoding="utf8")
    return folder


def main(dataset, before, after, out, repeats, csv_only=False):
    # Each build directory has a bench.exe and cmd.exe.
    builds = {"before": before, "after": after}
    out.mkdir(parents=True)
    if repeats < 1:
        raise ValueError("positive repeat count required")
    with (out / "timings.csv").open("w", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(["mode", "build", "frames", "run", "wall_ms", "peak_mib",
                         "prepare_ms", "compute_ms", "raw_m", "rpe_m", "shared_m"])
        for mode in (("csv",) if csv_only else ("paired", "eval")):
            for n in ((100000,) if csv_only else (10000, 100000, 1000000)):
                source = dataset / str(n)
                if csv_only:
                    source = csv_fixture(source, out / "input")
                expected = None
                elapsed = {k: [] for k in builds}
                for i in range(repeats):
                    for label in list(builds)[::1 if i % 2 == 0 else -1]:
                        build = builds[label]
                        if mode == "paired":
                            wall, peak, line = measure([build/"bench.exe", "--paired", source])
                            length, prep, raw, rpe, fit, *scores = map(float, line.split(","))
                            assert length == n and len(scores) == 3
                            compute = raw + rpe + fit
                        else:
                            dest = out / f"{label}-{n}-{i}"
                            wall, peak, _ = measure([build/"cmd.exe", "eval", "--config",
                                source/"job.json", "--out", dest, "--no-samples"])
                            prep = compute = ""
                            summary = json.loads((dest/"summary.json").read_text(encoding="utf8"))
                            assert summary["complete"] == n
                            scores = [summary["metrics"][k+":A"]["rmse"] for k in ("raw","rpe","shared")]
                            if label == "after" and i == 0:
                                original = out / f"before-{n}-0"
                                for f in original.iterdir():
                                    assert filecmp.cmp(f, dest/f.name, shallow=False), f
                        if expected is None:
                            expected = scores
                        assert scores == expected, (scores, expected)
                        elapsed[label].append(wall)
                        writer.writerow([mode, label, n, i+1, round(wall,3), round(peak,3),
                                         prep, compute, *scores])
                        stream.flush()
                print(mode, n, *(round(median(x), 2) for x in elapsed.values()), flush=True)


if __name__ == "__main__":
    if len(sys.argv) < 6 or sys.argv[6:] not in ([], ["--csv"]):
        sys.exit("usage: parser_perf.py DATASET BEFORE AFTER OUT REPEATS [--csv]")
    main(*(Path(p).resolve() for p in sys.argv[1:5]), int(sys.argv[5]), bool(sys.argv[6:]))
