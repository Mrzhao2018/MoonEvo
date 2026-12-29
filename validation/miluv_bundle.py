"""Generate or verify the per-flight Studio assets from miluv_suite.py outputs."""
import argparse
import csv
import gzip
import hashlib
from io import BytesIO, StringIO
import json
import math
from pathlib import Path
import re

from miluv_fetch import FLIGHTS, anchors
from miluv_localization import MODES, config, studio_run
from miluv_reliability import Flag
from miluv_sensors import ROBOTS


DEST = Path(__file__).resolve().parents[1] / "examples/miluv/flights"
CREDIT = (
    "Mohammed Shalaby, Syed Shabbir Ahmed, Nicholas Dahdah, Charles Cossette, Jerome Le Ny "
    "and James R. Forbes. MILUV v1, https://doi.org/10.25452/figshare.plus.28386041.v1 "
    "(CC BY 4.0, https://creativecommons.org/licenses/by/4.0/). MoonEvo derived 10 Hz "
    "diagnostics and, where supported, resampled motion capture and offline UWB + height "
    "estimates. Anchor surveys from the MILUV devkit, https://github.com/decargroup/miluv "
    "(MIT, https://github.com/Mrzhao2018/MoonEvo/blob/main/third_party/miluv/LICENSE)."
)


def diagnostic_rows(folder, start_ns, ticks):
    """Mirror the dashboard's 10 columns. Keep masked and unsupported windows."""
    with (folder / "reliability.csv").open(encoding="utf8", newline="") as stream:
        grid = ((start_ns + k * 100_000_000, j) for k in range(ticks) for j in range(3))
        for (t, j), row in zip(grid, csv.DictReader(stream), strict=True):
            flags = Flag(0)
            for name in filter(None, row["flags"].split("|")):
                flags |= Flag[name]
            scored = not (flags & (Flag.NO_SOLUTION | Flag.TEAM_HEIGHT | Flag.NO_TRUTH))
            if (int(row["t_ns"]) != t or row["robot_id"] != ROBOTS[j]
                    or int(row["scored"]) != int(scored)):
                raise ValueError(f"{folder.name}: inconsistent observation at {t} for {ROBOTS[j]}")
            first, last = (int(row[k]) / 1e6 if row[k] else None
                           for k in ("first_dt_ns", "last_dt_ns"))
            values = [float(row[k]) if row[k] else None
                      for k in ("xy_min", "peak_height_m", "anchors_error_m", "cooperative_error_m")]
            yield [t / 1e9, j + 1, int(row["anchor_count"]), first, last, values[0], values[1],
                   int(flags), *values[2:]]


def shared_project(folder):
    flight = folder.name
    project = json.loads((folder / "miluv.moonevo.json").read_text(encoding="utf8"))
    # Only publish a known two-run project, never arbitrary imported data or metadata.
    expected = [studio_run(folder, mode, flight) for mode in MODES]
    if (set(project) != {"schema", "title", "studio", "runs"}
            or project["schema"] != "moonevo.project/1" or project["title"] != "MILUV · " + flight
            or not re.fullmatch(r"MoonEvo Studio · v\d+\.\d+\.\d+", project["studio"])
            or project["runs"] != expected):
        raise ValueError(f"{flight}: unexpected project or inputs")
    for mode, run in zip(MODES, project["runs"], strict=True):
        if json.loads(run["request"]["config"]) != config(mode, flight):
            raise ValueError(f"{flight}: unexpected {mode} configuration")
        reference = run["request"].pop("reference")
        if project.setdefault("reference", reference) != reference:
            raise ValueError(f"{flight}: expected shared motion capture")
    return project


def source(folder):
    flight = folder.name
    record = json.loads((folder / "record.json").read_text(encoding="utf8"))
    start, stop = record["air_s"]
    layout = FLIGHTS[flight]["layout"]
    valid, ticks = record["valid"], record["air_ticks"]
    if (record["flight"] != flight or record["layout"] != layout
            or round(stop * 10) - round(start * 10) != ticks):
        raise ValueError(f"{flight}: unexpected source or time span")
    data = record["airborne"]
    info = dict(flight=flight, layout=layout, air_ticks=ticks, valid=valid, start_s=start, stop_s=stop,
                position=data["position"]["reduction_percent"] if valid else None,
                separation=data["separation"]["reduction_percent"] if valid else None)
    fixed = anchors(flight)
    bundle = dict(flight=flight, anchors=[list(fixed[i]) for i in range(6)],
                  project=shared_project(folder) if valid else None,
                  rows=list(diagnostic_rows(folder, round(start * 1e9), ticks)), credit=CREDIT)
    return info, bundle


def compress(bundle):
    # GzipFile avoids embedding the host OS, filename and current wall time.
    data = json.dumps(bundle, ensure_ascii=False, separators=(",", ":"), allow_nan=False)
    buffer = BytesIO()
    with gzip.GzipFile(filename="", mode="wb", fileobj=buffer, compresslevel=9, mtime=0) as f:
        f.write(data.encode("utf8"))
    return buffer.getvalue()


def position_rows(text):
    rows = csv.reader(StringIO(text))
    if next(rows) != ["t_ns", "robot_id", "x", "y", "z"]:
        raise ValueError("Unexpected position columns")
    for t, robot, x, y, z in rows:
        p = (float(x), float(y), float(z))
        if not all(map(math.isfinite, p)):
            raise ValueError("Nonfinite position")
        yield (int(t), robot), p


def check_project(saved, fresh, scored):
    def tracks(project):
        yield project.pop("reference")
        for run in project["runs"]:
            yield run["request"].pop("estimate")

    for k, (a, b) in enumerate(zip(tracks(saved), tracks(fresh), strict=True)):
        for (time, p), (other, q), row in zip(position_rows(a), position_rows(b), scored, strict=True):
            if (time != other or time != (round(row[0] * 1e9), ROBOTS[row[1] - 1])
                    or math.dist(p, q) > 1e-5):
                raise ValueError(f"Trajectory {k} differs at {time}")
    if saved != fresh:
        raise ValueError("Project metadata or evaluation settings changed")


def close(a, b, tol):
    return a is b if a is None or b is None else math.isclose(a, b, abs_tol=tol, rel_tol=0)


def verify(meta, raw, info, fresh):
    flight = info["flight"]
    digest = hashlib.sha256(raw).hexdigest()
    for metric in ("position", "separation"):
        if not close(meta[metric], info[metric], 0.02):
            raise ValueError(f"{flight}: inconsistent {metric} reduction")
        info[metric] = meta[metric]
    if meta != dict(info, file=f"{flight}.{digest[:12]}.bin", sha256=digest, bytes=len(raw)):
        raise ValueError(f"{flight}: index or asset digest mismatch")
    saved = json.loads(gzip.decompress(raw))
    scored = []
    for row, target in zip(saved.pop("rows"), fresh.pop("rows"), strict=True):
        if (len(row) != 10 or row[:5] != target[:5] or row[6:8] != target[6:8]
                or any(not close(row[k], target[k], 1e-5) for k in (5, 8, 9))):
            raise ValueError(f"{flight}: diagnostic mismatch at {target[:2]}")
        if not row[7] & (Flag.NO_SOLUTION | Flag.TEAM_HEIGHT | Flag.NO_TRUTH):
            scored.append(row)
    if len(scored) != 3 * info["valid"]:
        raise ValueError(f"{flight}: inconsistent scored count")
    if scored:
        check_project(saved.pop("project"), fresh.pop("project"), scored)
    if saved != fresh:
        raise ValueError(f"{flight}: unexpected bundle metadata")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="output directory from miluv_suite.py")
    parser.add_argument("--flight", choices=FLIGHTS, action="append", help="only check selected flights")
    parser.add_argument("--write", action="store_true", help="regenerate the complete catalog")
    args = parser.parse_args()
    if args.flight and args.write:
        parser.error("--write requires the full flight suite")
    index = DEST / "index.json"
    if args.write:
        entries = []
        DEST.mkdir(parents=True, exist_ok=True)
        for flight in FLIGHTS:
            info, bundle = source(args.folder / flight)
            raw = compress(bundle)
            digest = hashlib.sha256(raw).hexdigest()
            name = f"{flight}.{digest[:12]}.bin"
            meta = dict(info, file=name, sha256=digest, bytes=len(raw))
            verify(meta, raw, info, bundle)
            (DEST / name).write_bytes(raw)
            entries.append(meta)
        index.write_text(json.dumps(entries, indent=2, allow_nan=False) + "\n", encoding="utf8", newline="\n")
    entries = json.loads(index.read_text(encoding="utf8"))
    if [e["flight"] for e in entries] != list(FLIGHTS):
        raise ValueError("Expected all flights in catalog order")
    total = 0
    for meta in entries:
        flight = meta["flight"]
        if args.flight and flight not in args.flight:
            continue
        if not re.fullmatch(re.escape(flight) + r"\.[a-f0-9]{12}\.bin", meta["file"]):
            raise ValueError(f"{flight}: invalid filename")
        verify(meta, (DEST / meta["file"]).read_bytes(), *source(args.folder / flight))
        total += 1
    print(f"MILUV Studio bundles verified: {total} flights")


if __name__ == "__main__":
    main()
