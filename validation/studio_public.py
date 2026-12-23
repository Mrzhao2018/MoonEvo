"""Bundle only checksum-verified public pose pairs into a local Studio."""
from decimal import Decimal
import json
from pathlib import Path
import subprocess
from public_data import obtain


def euroc_estimate(text):
    rows = []
    previous = -1
    for line in text.splitlines():
        timestamp, pose = line.split(maxsplit=1)
        ns = round(Decimal(timestamp) * 10**9)
        if ns == previous:
            continue
        if ns < previous:
            raise ValueError("EuRoC estimate timestamps out of order")
        previous = ns
        rows.append(f"{ns // 10**9}.{ns % 10**9:09d} {pose}")
    return "\n".join(rows)


def main():
    cache = Path("out/suite-cache")
    cache.mkdir(parents=True, exist_ok=True)

    def load(name):
        return obtain(cache, name).read_text(encoding="utf8")

    source = dict(kitti=load("KITTI_00_gt.txt"), orb=load("KITTI_00_ORB.txt"),
                  sptam=load("KITTI_00_SPTAM.txt"), euroc=load("V102_groundtruth.csv"),
                  v102=euroc_estimate(load("V102.txt")))
    manifest = cache / "studio.json"
    manifest.write_text(json.dumps(source), encoding="utf8")
    subprocess.run(["node", "browser/build.cjs", "out/MoonEvo-Public.html", manifest], check=True)


if __name__ == "__main__":
    main()
