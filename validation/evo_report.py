"""Run after evo_perf.py. Measure ordinary eval separately and tabulate medians."""
import csv
import json
from pathlib import Path
from statistics import median
import sys

from evo_perf import measure


def main(root, repeats):
    cli = Path("_build/native/release/build/cmd/cmd.exe").resolve()
    with (root/"runs.csv").open() as f:
        rows = list(csv.DictReader(f))
    sizes = sorted({int(row["frames"]) for row in rows})
    if not sizes or repeats < 1:
        raise ValueError("expected completed paired benchmark and positive repeats")
    with (root/"eval.csv").open("x", newline="") as log:
        writer = csv.writer(log)
        writer.writerow(["frames", "run", "wall_ms", "peak_mib", "output_bytes"])
        for n in sizes:
            group = [r for r in rows if int(r["frames"]) == n]
            moon = [r for r in group if r["engine"] == "MoonEvo"]
            evo = [r for r in group if r["engine"] == "evo"]
            assert len(moon) == len(evo) > 0
            for k in ["prepare_ms","raw_ms","rpe_ms","align_ape_ms","compute_ms","wall_ms","peak_mib"]:
                a, b = [median(float(r[k]) for r in g) for g in (moon, evo)]
                print(n, k, a, b, round(b/a, 3) if a else "n/a", flush=True)
            folder = root/str(n)
            for i in range(repeats):
                out = folder/("eval-"+str(i+1))
                wall, peak, _ = measure([cli, "eval", "--config", folder/"job.json",
                                         "--out", out, "--no-samples"])
                s = json.loads((out/"summary.json").read_text(encoding="utf8"))
                assert s["complete"] == n and not (out/"samples.csv").exists()
                for k in ("raw", "rpe", "shared"):
                    metric = s["metrics"][k+":A"]
                    assert metric["valid"] == n-int(k == "rpe")
                    assert abs(metric["rmse"]-float(evo[0][k+"_m"])) < 1e-8
                size = sum(f.stat().st_size for f in out.iterdir())
                writer.writerow([n, i+1, round(wall, 3), round(peak, 3), size])
                log.flush()
                print("eval", n, i+1, round(wall), round(peak), size, flush=True)


if __name__ == "__main__":
    main(Path(sys.argv[1]).resolve(), int(sys.argv[2]))
