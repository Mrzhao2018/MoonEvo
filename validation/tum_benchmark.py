"""Compare MoonEvo against evo on pinned public TUM RGB-D trajectory pairs."""
import csv
from decimal import Decimal
import hashlib
import json
from pathlib import Path
import subprocess
import sys
from urllib.request import urlopen

import evo
from evo.core import metrics, sync
from evo.tools.file_interface import read_tum_trajectory_file
import numpy as np

REV = "d50976ebc62cbcc8c962b1137ac02fb7e903b914"
HASHES = {'fr2_desk_groundtruth': '0d8e0119a4e9592b886c5ca954472c3270c01814dd2059fbe196d5c24c8f3d17',
          'fr2_desk_ORB': '9601009dd5124a841ce58f5d9681f28cdaadde651db02e2e9151e335f4aa5ef4',
          'freiburg1_xyz-groundtruth': 'aac0319a6ef4e1cdf61e779d2152b95aa7e9f7b1749d6d18717b43ddabffede2',
          'freiburg1_xyz-rgbdslam': 'bbcd66c6e19e6037ee550c66d307c9a008ed29ef8bd9baa6bbda119a1a51a3ee'}
CASES = [("fr2_desk", "fr2_desk_groundtruth", "fr2_desk_ORB"),
         ("fr1_xyz", "freiburg1_xyz-groundtruth", "freiburg1_xyz-rgbdslam")]


def fetch(cache, stem):
    path = cache / (stem + ".txt")
    if path.exists():
        raw = path.read_bytes()
    else:
        url = f"https://raw.githubusercontent.com/MichaelGrupp/evo/{REV}/test/data/{path.name}"
        with urlopen(url, timeout=45) as response:
            raw = response.read()
    if hashlib.sha256(raw).hexdigest() != HASHES[stem]:
        raise ValueError(f"unexpected file content: {path}")
    if not path.exists():
        path.write_bytes(raw)
    return path


def extract(path, source, paired, target):
    # Preserve the source's exact decimal timestamps. evo selects the first
    # nearest sample on ties. Verify the selected pose, not just its timestamp.
    rows = [s for s in path.read_text().splitlines() if s.strip() and not s.startswith("#")]
    indices = np.searchsorted(source.timestamps, paired.timestamps)
    np.testing.assert_array_equal(source.timestamps[indices], paired.timestamps)
    np.testing.assert_array_equal(source.positions_xyz[indices], paired.positions_xyz)
    np.testing.assert_array_equal(source.orientations_quat_wxyz[indices], paired.orientations_quat_wxyz)
    assert np.all(np.diff(indices) > 0)
    target.write_text("".join(rows[i] + "\n" for i in indices), encoding="ascii")
    return [int(Decimal(rows[i].split()[0]) * 10**9) for i in indices]


def check(exe, cache, folder, reference, estimate):
    folder.mkdir()
    files = [fetch(cache, key) for key in (reference, estimate)]
    full = [read_tum_trajectory_file(p) for p in files]
    ref, est = sync.associate_trajectories(*full, max_diff=.01)
    cfg = json.loads((Path(__file__).parents[1] / "examples/pair.json").read_text())
    cfg.update(step=1, alignment="shared", tolerance_ns="10000000", max_span_ns="10000000")
    ticks = []
    for side, name, path, original, matched in zip(("reference", "estimate"),
            (reference, estimate), files, full, (ref, est)):
        target = folder / (side + ".tum")
        ticks.append(extract(path, original, matched, target))
        cfg[side][0].update(id="A", source=name, format="tum", frame=side, path=target.name)
    job = folder / "job.json"
    job.write_text(json.dumps(cfg, indent=2))
    root = folder / "run"
    subprocess.run([exe, "eval", "--config", job, "--out", root], check=True)
    summary = json.loads((root / "summary.json").read_text(encoding="utf8"))
    n = len(ref.timestamps)
    assert summary["complete"] == n == summary["frames"]
    result = dict(reference=len(full[0].timestamps), estimate=len(full[1].timestamps),
                  paired=n, coverage=n/len(full[1].timestamps),
                  max_skew_ms=max(abs(a-b) for a,b in zip(*ticks))/1e6)
    rows = {"shared": [], "rpe": []}
    with (root / "samples.csv").open(encoding="utf8") as stream:
        for row in csv.DictReader(stream):
            if row["metric"] in rows:
                assert row["valid"] == "1"
                rows[row["metric"]].append((int(row["t_ns"]), float(row["value"])))
    est.align(ref, correct_scale=False)
    for key, test in (("shared", metrics.APE(metrics.PoseRelation.translation_part)),
                      ("rpe", metrics.RPE(delta=1, all_pairs=True))):
        test.process_data((ref, est))
        times, errors = zip(*rows[key])
        assert list(times) == ticks[0][int(key == "rpe"):]
        np.testing.assert_allclose(errors, test.error, atol=1e-8, rtol=0)
        rmse = summary["metrics"][key+":A"]["rmse"]
        expected = float(np.sqrt(np.mean(test.error**2)))
        np.testing.assert_allclose(rmse, expected, atol=1e-8, rtol=0)
        result[key] = dict(samples=len(errors), moonevo_m=rmse, evo_m=expected,
                           max_abs_delta_m=float(np.max(np.abs(test.error-errors))))
    return result


def main(exe, cache, out):
    cache.mkdir(parents=True, exist_ok=True)
    out.mkdir(parents=True)
    result = {"evo": evo.__version__, "source_revision": REV}
    for name, ref, est in CASES:
        result[name] = check(exe, cache, out / name, ref, est)
    text = json.dumps(result, indent=2)
    (out / "validation.json").write_text(text)
    print(text)


if __name__ == "__main__":
    main(*map(Path, sys.argv[1:]))
