"""Numerical comparison on pinned public data. No performance timing here."""
import copy
import hashlib
import json
from pathlib import Path
import subprocess
import sys
from urllib.request import urlopen

import evo
from evo.core import metrics, sync
from evo.tools import file_interface as io
import numpy as np
from scipy.spatial.transform import Rotation
from tum_benchmark import REV, HASHES, CASES, fetch

FILES = {
    "fr2_desk_ORB_kf_mono.txt": "bf5550abc204be564b9922375c2e3a53570867faaf96adcace0bdc07a3affaac",
    "freiburg1_xyz-ORB_kf_mono.txt": "f73ff3643d5fd38f99d01eaf96227a1af6437ca90aa2d2d35ab2f794bc36d5de",
    "KITTI_00_gt.txt": "90791a4113df979b149fa9e1104e960ea59f525a8318a202dbb6aec1a3d88793",
    "KITTI_00_ORB.txt": "13437093039ccd585d03feb327a6f809a5e12a05a3be33d26192025411eded10",
    "KITTI_00_SPTAM.txt": "d364788759ed2c281be91b82fba9bb17d5e77811f1fb6953873b35208ccee0cf",
    "V102.txt": "b8dd5ce6907cb00a57521767113fbe9fb640034208941aae5a7ee6ee81d2ecdc",
    "V102_groundtruth.csv": "fed415eee44313584b9c4f61010dac146d5e4a4a35301db25b1ecd7d4d91b5f0",
}


def obtain(cache, name):
    path = cache / name
    if not path.exists():
        with urlopen(f"https://raw.githubusercontent.com/MichaelGrupp/evo/{REV}/test/data/{name}",
                     timeout=60) as response:
            raw = response.read()
        if hashlib.sha256(raw).hexdigest() != FILES[name]:
            raise ValueError(name)
        path.write_bytes(raw)
    if hashlib.sha256(path.read_bytes()).hexdigest() != FILES[name]:
        raise ValueError(name)
    return path


def cases(cache):
    for label, ref, est in CASES:
        reference = io.read_tum_trajectory_file(fetch(cache, ref))
        yield label, reference, io.read_tum_trajectory_file(fetch(cache, est))
        mono = ref.split("_groundtruth")[0].split("-groundtruth")[0]
        name = mono + ("-" if label == "fr1_xyz" else "_") + "ORB_kf_mono.txt"
        yield label+"_mono", reference, io.read_tum_trajectory_file(obtain(cache, name))
    yield ("EuRoC_V102", io.read_euroc_csv_trajectory(obtain(cache, "V102_groundtruth.csv")),
           io.read_tum_trajectory_file(obtain(cache, "V102.txt")))
    for method in ("ORB", "SPTAM"):
        yield ("KITTI_00_"+method, io.read_kitti_poses_file(obtain(cache, "KITTI_00_gt.txt")),
               io.read_kitti_poses_file(obtain(cache, "KITTI_00_"+method+".txt")))


def canonical(folder, name, track):
    # Project rounded KITTI matrices to rotations once, then feed both tools
    # the exact same file. Pose index replaces time after association.
    q = Rotation.from_matrix(np.asarray(track.poses_se3)[:, :3, :3]).as_quat()
    path = folder / (name+".tum")
    np.savetxt(path, np.column_stack([np.arange(track.num_poses), track.positions_xyz, q]),
               fmt="%d"+" %.17g"*7)
    return io.read_tum_trajectory_file(path)


def check(bench, root, name, reference, estimate):
    folder = root / name
    folder.mkdir()
    info = dict(reference=reference.num_poses, estimate=estimate.num_poses)
    if name.startswith("KITTI"):
        assert reference.num_poses == estimate.num_poses
        info["matching"] = "index"
    else:
        reference, estimate = sync.associate_trajectories(reference, estimate, max_diff=.01)
        skew = np.abs(reference.timestamps - estimate.timestamps)
        assert np.max(skew) <= .01
        info.update(matching="10ms", max_skew_ms=float(skew.max()*1000),
                    reused_ref=int(len(skew)-len(np.unique(reference.timestamps))))
    r = canonical(folder, "reference", reference)
    x = canonical(folder, "estimate", estimate)
    info["pairs"] = n = r.num_poses
    assert n == x.num_poses and n >= 3
    subprocess.run([bench, "--accuracy", folder], check=True)
    moon = json.loads((folder/"moon.json").read_text())
    info["metrics"] = results = {}

    def compare(key, metric, poses, step=0):
        metric.process_data((r, poses))
        if step:
            np.testing.assert_array_equal(metric.delta_ids, np.arange(step, n))
        values = np.asarray(moon["series"][key])
        target = np.asarray(metric.error)
        assert target.shape == values.shape == (n-step,)
        assert np.isfinite(values).all() and np.isfinite(target).all()
        rmse = float(metric.get_statistic(metrics.StatisticsType.rmse))
        np.testing.assert_allclose(values, target, rtol=0, atol=1e-8)
        np.testing.assert_allclose(moon["rmse"][key], rmse, rtol=0, atol=1e-8)
        results[key] = dict(count=n-step, moon=moon["rmse"][key], evo=rmse,
                            max_abs=float(np.max(np.abs(values-target))))

    relations = {"m": metrics.PoseRelation.translation_part,
                 "deg": metrics.PoseRelation.rotation_angle_deg}
    for mode in ("raw", "se3", "sim3"):
        poses = copy.deepcopy(x)
        if mode != "raw":
            _, _, scale = poses.align(r, correct_scale=mode == "sim3")
            if mode == "sim3":
                np.testing.assert_allclose(moon["scale"], scale, atol=1e-10, rtol=1e-10)
                info.update(scale=moon["scale"], evo_scale=float(scale))
        for unit, relation in relations.items():
            compare(mode+"_"+unit, metrics.APE(relation), poses)
    info["unavailable_steps"] = [k for k in (1, 10, 50) if k >= n]
    for k in (1, 10, 50):
        if k >= n:
            continue
        for unit, relation in relations.items():
            compare(f"rpe{k}_{unit}", metrics.RPE(relation, delta=k, all_pairs=True), x, k)
    print(name, n, info["scale"], max(m["max_abs"] for m in results.values()), flush=True)
    return info


def main(bench, cache, out):
    cache.mkdir(parents=True, exist_ok=True)
    out.mkdir(parents=True)
    data = dict(evo=evo.__version__, revision=REV, cases={})
    for args in cases(cache):
        data["cases"][args[0]] = check(bench, out, *args)
    (out/"accuracy.json").write_text(json.dumps(data, indent=2)+"\n")


if __name__ == "__main__":
    if sys.argv[1] == "--smoke":
        bench, folder = map(Path, sys.argv[2:])
        check(bench, folder, "smoke", io.read_tum_trajectory_file(folder/"reference.tum"),
              io.read_tum_trajectory_file(folder/"estimate.tum"))
    else:
        main(*map(Path, sys.argv[1:]))
