"""Build or check the Studio sample from a verified MILUV localization run."""
import argparse
from copy import deepcopy
import csv
from io import StringIO
import json
import math
from pathlib import Path


SAMPLE = Path(__file__).resolve().parents[1] / "examples/miluv/sample.json"
ROBOTS = ("ifo001", "ifo002", "ifo003")


def compact(path):
    project = json.loads(path.read_text(encoding="utf8"))
    if (project["schema"] != "moonevo.project/1"
            or project["title"] != "MILUV · default_3_random_0"
            or [r["name"] for r in project["runs"]] != ["Anchors", "Cooperative"]):
        raise ValueError("Expected the two-run MILUV localization project")
    first, second = project["runs"]
    reference = first["request"].pop("reference")
    if reference != second["request"].pop("reference"):
        raise ValueError("MILUV runs must share one reference trajectory")
    for run in project["runs"]:
        if "10.25452/figshare.plus.28386041.v1" not in run["note"] or "CC BY 4.0" not in run["note"]:
            raise ValueError("Missing MILUV attribution")
    return dict(reference=reference, runs=project["runs"], title=project["title"],
                schema=project["schema"], studio=project["studio"])


def positions(text):
    rows = csv.reader(StringIO(text))
    if next(rows) != ["t_ns", "robot_id", "x", "y", "z"]:
        raise ValueError("Expected position-only tracks")
    grid = ((str(t), robot) for t in range(16_000_000_000, 44_000_000_000, 100_000_000)
            for robot in ROBOTS)
    for (t, robot), (timestamp, member, x, y, z) in zip(grid, rows, strict=True):
        xyz = float(x), float(y), float(z)
        if (timestamp, member) != (t, robot) or not all(map(math.isfinite, xyz)):
            raise ValueError(f"Invalid MILUV position at {t} ns for {robot}")
        yield xyz


def check(sample, fresh):
    # Compare every coordinate without rounding or rewriting the published CSVs.
    def split(data):
        metadata = deepcopy(data)
        tracks = {"reference": metadata.pop("reference")}
        for run in metadata["runs"]:
            tracks[run["name"]] = run["request"].pop("estimate")
        return metadata, tracks

    saved, actual = split(sample)
    expected, target = split(fresh)
    if saved != expected:
        raise ValueError("Studio project metadata or evaluation settings changed")
    for label, text in target.items():
        for i, (p, q) in enumerate(zip(positions(actual[label]), positions(text), strict=True)):
            if math.dist(p, q) > 1e-5:
                raise ValueError(f"{label} row {i + 2} differs by more than 1e-5 m")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="output directory from miluv_localization.py")
    parser.add_argument("--write", action="store_true", help="regenerate the checked-in sample")
    args = parser.parse_args()
    fresh = compact(args.folder / "miluv.moonevo.json")
    content = (json.dumps(fresh, ensure_ascii=False, indent=2, allow_nan=False) + "\n"
               if args.write else SAMPLE.read_text(encoding="utf8"))
    check(json.loads(content), fresh)
    if args.write:
        SAMPLE.write_text(content, encoding="utf8", newline="\n")
    print("MILUV Studio sample verified: 3 tracks x 840 positions, shared reference")
