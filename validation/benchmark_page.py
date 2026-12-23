"""Build an offline, data-backed HTML comparison from validated outputs."""
import csv
import json
from pathlib import Path
from statistics import median
import sys


def main(perf, poses, fleet, sync, dest):
    with (perf/"runs.csv").open() as f:
        runs = list(csv.DictReader(f))
    with (perf/"eval.csv").open() as f:
        cli = list(csv.DictReader(f))
    suites = json.loads((poses/"accuracy.json").read_text())
    groups = json.loads((fleet/"fleet.json").read_text())
    assert suites["evo"] == groups["evo"]
    sizes = sorted({int(row["frames"]) for row in runs})
    series = {}
    for n in sizes:
        result = {}
        for engine in ["MoonEvo", "evo", "CLI"]:
            rows = [r for r in (cli if engine == "CLI" else runs)
                    if int(r["frames"]) == n and r.get("engine", "CLI") == engine]
            assert sorted(r["run"] for r in rows) == ["1", "2", "3"]
            result[engine] = {k: median(float(row[k]) for row in rows)
                              for k in rows[0] if k.endswith(("_ms", "_mib"))}
            result[engine]["runs"] = [float(row["wall_ms"]) for row in rows]
        series[n] = result
    association = json.loads((sync/"sync.json").read_text())
    data = dict(perf=series, suite=suites, fleet=groups, sync=association)
    template = Path(__file__).with_name("benchmark.html").read_text(encoding="utf8")
    payload = json.dumps(data, allow_nan=False, separators=(",", ":")).replace("<", "\\u003c")
    dest.write_text(template.replace("/*DATA*/", payload), encoding="utf8")


if __name__ == "__main__":
    main(*map(Path, sys.argv[1:]))
