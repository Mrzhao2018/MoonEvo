"""Paired TUM accuracy + Windows whole-process and kernel benchmarks."""
import csv
import ctypes as ct
import json
import os
from pathlib import Path
import subprocess
import sys
import time

for var in ("OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS", "OMP_NUM_THREADS"):
    os.environ[var] = "1"


def evo_job(folder, dump=False):
    import numpy as np
    from evo.core import metrics
    from evo.tools.file_interface import read_tum_trajectory_file
    clock = time.perf_counter
    start = clock()
    paths = tuple(read_tum_trajectory_file(folder / (name + ".tum"))
                  for name in ("reference", "estimate"))
    ref, est = paths
    n = ref.num_poses
    assert np.array_equal(ref.timestamps, est.timestamps)
    # MoonEvo materializes orientation matrices in its parser. Materialize
    # evo's lazy SE(3) poses here so their construction is charged to preparation.
    assert len(ref.poses_se3) == len(est.poses_se3) == n
    ready = clock()
    def score(metric, key):
        metric.process_data(paths)
        err = metric.error
        assert len(err) == n - int(key == "rpe")
        if dump:
            np.save(folder / (key + ".npy"), err)
        # Same statistics as MoonEvo stats(), only RMSE crosses the process boundary.
        np.mean(err), np.quantile(err, [.5, .95]), np.max(err)
        return float(np.sqrt(np.mean(err**2)))

    raw = score(metrics.APE(metrics.PoseRelation.translation_part), "raw")
    a = clock()
    rpe = score(metrics.RPE(delta=1, all_pairs=True), "rpe")
    b = clock()
    est.align(ref, correct_scale=False)
    aligned = score(metrics.APE(metrics.PoseRelation.translation_part), "shared")
    finish = clock()
    print(n, *((y-x)*1000 for x, y in [(start, ready), (ready, a), (a, b), (b, finish)]),
          raw, rpe, aligned, sep=",")


def fixture(folder, n):
    import numpy as np
    from scipy.spatial.transform import Rotation
    folder.mkdir()
    rng = np.random.default_rng(20261223)
    shift = Rotation.from_rotvec([.15, -.22, .63])
    with (folder/"reference.tum").open("w") as ref, (folder/"estimate.tum").open("w") as est:
        for i in range(0, n, 10000):
            t = np.arange(i, min(i+10000, n))/50.
            xyz = np.column_stack([6*np.cos(.17*t), 4*np.sin(.23*t), np.sin(.31*t)])
            rot = Rotation.from_euler("zy", np.column_stack([.17*t, .2*np.sin(t)]))
            noise = rng.normal(size=(len(t), 6))
            moved = shift.apply(xyz) + [2, -3, 1] + .01*noise[:, :3]
            turned = shift * rot * Rotation.from_rotvec(.002*noise[:, 3:])
            for file, pos, q in [(ref, xyz, rot), (est, moved, turned)]:
                np.savetxt(file, np.column_stack([t, pos, q.as_quat()]), fmt="%.9f"+" %.15g"*7)
    cfg = json.loads(Path("examples/pair.json").read_text())
    cfg["alignment"] = "shared"
    for side in ("reference", "estimate"):
        cfg[side][0].update(format="tum", id="A", path=side+".tum")
    (folder/"job.json").write_text(json.dumps(cfg))


def measure(cmd):
    # PROCESS_MEMORY_COUNTERS, query the OS peak rather than instantaneous RSS.
    class Counters(ct.Structure):
        _fields_ = [("cb", ct.c_uint32), ("faults", ct.c_uint32), ("peak", ct.c_size_t),
                    ("rest", ct.c_size_t*7)]
    info = Counters()
    info.cb = ct.sizeof(info)
    read = ct.windll.psapi.GetProcessMemoryInfo
    peak = 0
    start = time.perf_counter()
    with subprocess.Popen(cmd, stdout=subprocess.PIPE, text=True) as p:
        while p.poll() is None:
            if read(ct.c_void_p(int(p._handle)), ct.byref(info), info.cb):
                peak = max(peak, info.peak)
            try:
                p.wait(timeout=.005)
            except subprocess.TimeoutExpired:
                pass
        elapsed = (time.perf_counter()-start)*1000
        line = p.stdout.read().strip()
        if p.returncode or not peak:
            raise RuntimeError((cmd, p.returncode, line))
    return elapsed, peak/2**20, line


def run(root, sizes, repeat):
    import numpy as np
    import evo
    import site
    # A Windows venv python.exe may be a redirector. Measure the interpreter
    # itself with the same packages, not its small launcher process.
    interpreter = sys._base_executable
    os.environ["PYTHONPATH"] = os.pathsep.join(site.getsitepackages())
    os.environ["PYTHONNOUSERSITE"] = "1"
    if repeat < 1 or not sizes or min(sizes) < 100:
        raise ValueError("usage: evo_perf.py NEW_DIR REPEATS FRAMES [FRAMES ...] (>=100)")
    if os.name != "nt":
        raise RuntimeError("Windows required for working set counters")
    bench = Path("_build/native/release/build/bench/bench.exe").resolve()
    cli = bench.parents[1]/"cmd"/"cmd.exe"
    version = subprocess.check_output([interpreter, "-c",
        "import evo,numpy,sys;print(sys.version.split()[0],evo.__version__,numpy.__version__)"], text=True)
    assert version.strip().split() == [sys.version.split()[0], evo.__version__, np.__version__]
    root.mkdir(parents=True)
    print("Python", sys.version.split()[0], "NumPy", np.__version__, "evo", evo.__version__, flush=True)
    with (root/"runs.csv").open("w", newline="") as log:
        writer = csv.writer(log)
        writer.writerow("frames,run,engine,wall_ms,peak_mib,prepare_ms,raw_ms,rpe_ms,align_ape_ms,compute_ms,raw_m,rpe_m,shared_m".split(","))
        for n in sizes:
            folder = root/str(n)
            fixture(folder, n)
            print("generated", n, flush=True)
            commands = {"MoonEvo": [bench, "--paired", folder],
                        "evo": [interpreter, __file__, "worker", folder]}
            for i in range(repeat):
                results = []
                for name in list(commands)[::1 if i%2 == 0 else -1]:
                    wall, peak, line = measure(commands[name])
                    frames, prep, raw, rpe, align, *scores = map(float, line.split(","))
                    if name == "evo" and peak < 25:
                        raise RuntimeError("check interpreter memory accounting")
                    assert frames == n and len(scores) == 3 and np.isfinite(scores).all()
                    compute = raw+rpe+align
                    writer.writerow([n, i+1, name, *[round(v, 3) for v in
                        (wall, peak, prep, raw, rpe, align, compute)], *scores])
                    log.flush()
                    results.append(scores)
                    print(n, i+1, name, round(wall), round(peak), round(compute), flush=True)
                np.testing.assert_allclose(*results, rtol=0, atol=1e-8)
            if n <= 100000:
                evo_job(folder, dump=True)
                dest = folder/"cli"
                subprocess.run([cli,"eval","--config",folder/"job.json","--out",dest],
                               stdout=subprocess.DEVNULL,check=True)
                check_rows(folder, dest)


def check_rows(folder, dest):
    import numpy as np
    rows = {k: [] for k in ("raw", "rpe", "shared")}
    with (dest/"samples.csv").open(newline="") as src:
        for row in csv.DictReader(src):
            key = row["metric"]
            if key in rows:
                assert row["valid"] == "1"
                assert int(row["t_ns"]) == (len(rows[key])+int(key=="rpe"))*20000000
                rows[key].append(float(row["value"]))
    result = {}
    for key, values in rows.items():
        target = np.load(folder/(key+".npy"))
        np.testing.assert_allclose(values, target, atol=1e-8, rtol=0)
        result[key] = dict(count=len(values), max_abs_delta_m=float(np.max(np.abs(values-target))))
    (folder/"accuracy.json").write_text(json.dumps(result, indent=2))
    print(result, flush=True)


if __name__ == "__main__":
    if sys.argv[1] == "worker":
        evo_job(Path(sys.argv[2]))
    else:
        run(Path(sys.argv[1]).resolve(), [int(n) for n in sys.argv[3:]], int(sys.argv[2]))
