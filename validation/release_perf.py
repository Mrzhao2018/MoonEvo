"""Alternate two native builds on identical inputs, checking output before timing comparisons."""
import csv
import hashlib
import json
import os
from pathlib import Path
from statistics import median
import subprocess
import sys
from tempfile import TemporaryDirectory
import time

import evo_perf


def measure(cmd):
    if sys.platform == "win32":
        elapsed, peak, _ = evo_perf.measure(cmd)
        return elapsed, peak
    if sys.platform != "linux":
        raise RuntimeError("This benchmark supports Linux and Windows process memory counters")
    start = time.perf_counter()
    with subprocess.Popen(cmd, stdout=subprocess.DEVNULL) as child:
        _, status, usage = os.wait4(child.pid, 0)
        elapsed = (time.perf_counter() - start) * 1000
        child.returncode = os.waitstatus_to_exitcode(status)
        if child.returncode:
            raise subprocess.CalledProcessError(child.returncode, cmd)
    return elapsed, usage.ru_maxrss / 1024


def run(before, after, generator, out, repeats):
    if repeats < 1:
        raise ValueError("positive repeat count required")
    out.mkdir(parents=True)
    # Generate TUM in a separate process to keep NumPy out of the timing parent.
    subprocess.run([sys.executable, __file__, "--tum", out/"single"], check=True)
    subprocess.run([generator, "--fixture", "10000", out/"fleet"], check=True)
    builds = [(exe, subprocess.check_output([exe, "--version"], text=True).strip())
              for exe in (before, after)]
    with (out/"timings.csv").open("w", newline="", encoding="utf8") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(["case", "frames", "mode", "round", "version", "wall_ms",
                         "peak_mib", "valid", "total", "raw_rmse_m", "samples_bytes"])
        for name, n, job in [("single", 100000, "job.json"), ("fleet", 10000, "config.json")]:
            expected = None
            samples_digest = None
            for compact in (True, False):
                mode = "compact" if compact else "full"
                timings = {exe: [] for exe, _ in builds}
                for i in range(repeats):
                    for exe, version in builds[::1 if i % 2 == 0 else -1]:
                        with TemporaryDirectory(dir=out) as temp:
                            dest = Path(temp)/"run"
                            args = [exe, "eval", "--config", out/name/job, "--out", dest]
                            elapsed, peak = measure(args + (["--no-samples"] if compact else []))
                            report = json.loads((dest/"summary.json").read_bytes())
                            assert report["version"] == version and report["frames"] == n
                            result = (report["complete"], report["metrics"], report["events"])
                            if expected is None:
                                expected = result
                            assert result == expected, (name, version, i)
                            samples = dest/"samples.csv"
                            assert samples.exists() != compact
                            if not compact:
                                digest = hashlib.sha256()
                                with samples.open("rb") as src:
                                    for block in iter(lambda: src.read(1024*1024), b""):
                                        digest.update(block)
                                if samples_digest is None:
                                    samples_digest = digest.digest()
                                assert digest.digest() == samples_digest, (name, version, i)
                            raw = report["metrics"]["raw:team"]
                            writer.writerow([name, n, mode, i+1, version, round(elapsed, 3),
                                             round(peak, 3), raw["valid"], raw["total"], raw["rmse"],
                                             0 if compact else samples.stat().st_size])
                            stream.flush()
                            timings[exe].append((elapsed, peak))
                for exe, version in builds:
                    print(name, mode, version, "medians (ms, MiB)",
                          *(round(median(col), 2) for col in zip(*timings[exe])), flush=True)


if __name__ == "__main__":
    if sys.argv[1:2] == ["--tum"]:
        evo_perf.fixture(Path(sys.argv[2]), 100000)
    elif len(sys.argv) == 6:
        run(*(Path(p).resolve() for p in sys.argv[1:5]), int(sys.argv[5]))
    else:
        sys.exit("usage: release_perf.py OLD_CLI NEW_CLI NEW_BENCH NEW_DIR REPEATS")
