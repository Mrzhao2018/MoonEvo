"""Pinned public trajectory downloads shared by validation and offline Studio."""
import hashlib
from urllib.request import urlopen

REV = "d50976ebc62cbcc8c962b1137ac02fb7e903b914"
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
