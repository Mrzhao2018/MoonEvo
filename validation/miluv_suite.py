"""Paired MILUV replay across all three-robot, two-tag flights in v1."""
import argparse
import csv
import json
from pathlib import Path
import subprocess

import numpy as np
from scipy.ndimage import median_filter

from miluv_fetch import FLIGHTS, fetch, fetch_sensors
from miluv_localization import (MODES, SOURCE, config, dump, read_estimate, studio_run,
                                write_reference)
from miluv_score import paired_summary, verify_comparison, verify_report
from miluv_sensors import HALF_WINDOW_NS, HEIGHT_BIAS, MAX_HEIGHT_GAP_NS, ROBOTS, _rows, prepare

STEP = 100_000_000
FIXED = (160, 440)  # Original 28 s experiment in units of 100 ms.
KEYS = ("position", "separation")
PAIRS = ((0, 1), (0, 2), (1, 2))


def airborne_grid(paths):
    """Estimate takeoff and landing from height only, never from pose or errors."""
    starts, stops, spikes = [], [], []
    for i, robot in enumerate(ROBOTS):
        rows = list(_rows(paths[robot]["height"], "range"))
        times = np.array([t for t, _ in rows], dtype=np.int64)
        z = np.array([float(v) for _, v in rows]) - HEIGHT_BIAS[i]
        if not np.all(np.diff(times) > 0) or not np.all(np.isfinite(z)):
            raise ValueError(f"invalid heights for {robot}")
        grid = np.arange((times[0] + STEP - 1) // STEP, times[-1] // STEP + 1)
        air = grid[median_filter(np.interp(grid * STEP, times, z), size=11) > 0.6]
        if not air.size:
            raise ValueError(f"no takeoff for {robot}")
        starts.append(air[0])
        stops.append(air[-1])
        spikes.extend(times[z >= 3.0])
    # Trim one second on each side of the joint flight envelope.
    start, end = int(max(starts)) + 10, int(min(stops)) - 10
    if end <= start:
        raise ValueError("no overlapping flight")
    ticks = np.arange(min(start, FIXED[0]), max(end, FIXED[1]), dtype=np.int64) * STEP
    airborne = (ticks >= start * STEP) & (ticks < end * STEP)
    fixed = (ticks >= FIXED[0] * STEP) & (ticks < FIXED[1] * STEP)
    # Conservative padding covers interpolation at the ends of the solver window.
    bad_height = np.zeros(len(ticks), dtype=bool)
    for t in spikes:
        bad_height |= np.abs(ticks - t) <= HALF_WINDOW_NS + MAX_HEIGHT_GAP_NS
    return ticks, airborne, fixed, bad_height


def geometry(packet, ticks):
    """Check the same necessary support as the native initializer for each robot."""
    valid = np.ones(len(ticks), dtype=bool)
    bracketed = np.ones(len(ticks), dtype=bool)

    def xy(p):
        return p["offset"]["x"], p["offset"]["y"]

    for robot in range(3):
        links = [r for r in packet["ranges"] if r["a"]["robot"] == robot and r["b"]["robot"] == -1]
        times = np.array([int(r["time"]) for r in links], dtype=np.int64)
        left = np.searchsorted(times, ticks - HALF_WINDOW_NS)
        right = np.searchsorted(times, ticks + HALF_WINDOW_NS)
        for i, (lo, hi) in enumerate(zip(left, right)):
            if hi - lo < 5 or times[lo] == times[hi-1]:
                valid[i] = False
                continue
            window = links[lo:hi]
            bracketed[i] &= times[lo] < ticks[i] < times[hi-1]
            tags = {xy(link["a"]) for link in window}
            anchors = {xy(link["b"]) for link in window}
            # All triples in the five published surveys are non-collinear.
            if len(tags) < 2 or len(anchors) < 3:
                valid[i] = False
    return valid, valid & bracketed


def reference(paths, ticks):
    """Mask all three robots together if any pose needs extrapolation or a long gap."""
    valid = np.ones(len(ticks), dtype=bool)
    tracks = []
    for robot in ROBOTS:
        rows = list(_rows(paths[robot], *("pose.position." + k for k in "xyz")))
        times = np.array([r[0] for r in rows], dtype=np.int64)
        xyz = np.array([r[1:] for r in rows], dtype=float)
        if not np.all(np.diff(times) > 0) or not np.isfinite(xyz).all():
            raise ValueError(f"invalid motion capture for {robot}")
        lo = np.searchsorted(times, ticks, side="right") - 1
        hi = np.searchsorted(times, ticks)
        valid &= (lo >= 0) & (hi < len(times))
        valid &= times[np.minimum(hi, len(times)-1)] - times[np.maximum(lo, 0)] <= 50_000_000
        tracks.append(np.column_stack([np.interp(ticks, times, axis) for axis in xyz.T]))
    return np.stack(tracks, axis=1), valid


def errors(truth, xyz):
    def separations(p):
        return np.column_stack([np.linalg.norm(p[:, a] - p[:, b], axis=1) for a, b in PAIRS])

    return dict(position=np.linalg.norm(xyz - truth, axis=2),
                separation=np.abs(separations(xyz) - separations(truth)))


def compare(modes, mask):
    """Report pooled and per-member RMSE plus direction of paired frame differences."""
    if not mask.any():
        return None
    a, b = [{k: v[mask] for k, v in m.items()} for m in modes]
    result = paired_summary(*({k: np.mean(v**2, axis=1) for k, v in m.items()} for m in (a, b)))
    for key in KEYS:
        for name, values in zip(MODES, (a, b)):
            result[key][name + "_by_id_m"] = np.sqrt(np.mean(values[key]**2, axis=0)).tolist()
            result[key][name + "_p95_m"] = float(np.percentile(values[key], 95))
    return result


def replay(cli, path, flight, ticks, reference_tracks, estimates, scores):
    """Run CLI reports on the exact airborne subset and cross-check with NumPy."""
    def split(tracks):
        return {r: tracks[:, i] for i, r in enumerate(ROBOTS)}

    truth = split(reference_tracks)
    write_reference(path / "reference.csv", truth, ticks)
    results = {}
    for mode, xyz in zip(MODES, estimates):
        est = split(xyz)
        write_reference(path / (mode + ".csv"), est, ticks)
        job = path / (mode + ".json")
        dump(job, config(mode, flight))
        subprocess.run([cli, "eval", "--config", job, "--out", path / mode], check=True)
        results[mode], mse = verify_report(path / mode, ticks, truth, est, subset=True)
        for key in KEYS:
            np.testing.assert_allclose(np.sqrt(mse[key].mean()), scores[key][mode + "_rmse_m"],
                                       rtol=1e-9, atol=1e-9)
    subprocess.run([cli, "compare", "--out", path / "compare", *(path / m for m in MODES)], check=True)
    verify_comparison(path / "compare", ticks, results, subset=True)
    version = subprocess.check_output([cli, "--version"], text=True).strip()
    dump(path / "miluv.moonevo.json", dict(schema="moonevo.project/1", title="MILUV · " + flight,
         studio="MoonEvo Studio · v" + version, runs=[studio_run(path, m, flight) for m in MODES]))


def solve(bench, cli, cache, path, flight):
    path.mkdir(parents=True, exist_ok=False)
    sensors = fetch_sensors(cache, flight)
    ticks, air, fixed, bad_height = airborne_grid(sensors)
    packet, counts = prepare(sensors, ticks, flight)
    supported, bracketed = geometry(packet, ticks)
    record = dict(flight=flight, layout=FLIGHTS[flight]["layout"], source=SOURCE.format(flight),
                  air_s=[ticks[air][0] / 1e9, (ticks[air][-1] + STEP) / 1e9],
                  air_ticks=int(air.sum()), anchor_supported=int((supported & air).sum()),
                  sensor_window_ns=counts["window_ns"], anchor_ranges=counts["anchor_ranges"],
                  peer_ranges=counts["peer_ranges"], mocap_supported=0, valid=0, fixed_valid=0,
                  bracketed_valid=0, airborne=None, unfiltered=None, fixed=None, bracketed=None)
    if not supported.any():
        record["reason"] = "No joint window with sufficient anchor observations"
        return record
    inputs = path / "solver"
    inputs.mkdir()
    packet["ticks"] = [r for ok, r in zip(supported, packet["ticks"]) if ok]
    dump(inputs / "observations.json", packet)
    subprocess.run([bench, "--miluv", inputs], check=True)
    estimates = []
    for m in MODES:
        values = read_estimate(inputs / (m + ".csv"), ticks[supported])
        estimates.append(np.stack([values[r] for r in ROBOTS], axis=1))
    # Motion capture is accessed only once both estimates cover every eligible tick.
    truth, valid = reference(fetch(cache, flight), ticks[supported])
    modes = [errors(truth, v) for v in estimates]
    full = valid & air[supported]
    clean = full & ~bad_height[supported]
    original = valid & fixed[supported]
    interior = clean & bracketed[supported]
    record.update(mocap_supported=int(full.sum()), valid=int(clean.sum()),
                  fixed_valid=int(original.sum()), fixed=compare(modes, original),
                  bracketed_valid=int(interior.sum()), bracketed=compare(modes, interior),
                  unfiltered=compare(modes, full), airborne=compare(modes, clean))
    with (path / "coverage.csv").open("w", newline="", encoding="utf8") as stream:
        coverage = csv.writer(stream)
        coverage.writerow(["t_ns", "airborne", "anchors", "mocap", "height_ok", "bracketed"])
        truth_ok = iter(valid)
        for t, flying, ok, bad, both in zip(ticks, air, supported, bad_height, bracketed):
            coverage.writerow([t, int(flying), int(ok), int(next(truth_ok)) if ok else "",
                               int(not bad), int(both)])
    if clean.any():
        replay(cli, path, flight, ticks[supported][clean], truth[clean],
               [v[clean] for v in estimates], record["airborne"])
    return record


def summary_row(record):
    row = {k: record[k] for k in ("flight", "layout", "air_ticks", "anchor_supported",
                                   "mocap_supported", "valid", "fixed_valid", "bracketed_valid")}
    row["start_s"], row["stop_s"] = record["air_s"]
    for key, ids in zip(KEYS, (("1", "2", "3"), ("12", "13", "23"))):
        current = record["airborne"]
        item = current[key] if current else {}
        for field in ("anchors_rmse_m", "cooperative_rmse_m", "reduction_percent", "improved_ticks",
                      "anchors_p95_m", "cooperative_p95_m"):
            row[key + "_" + field] = item.get(field)
        for j, name in enumerate(ids):
            for mode in MODES:
                row[f"{key}_{name}_{mode}_m"] = item[mode + "_by_id_m"][j] if current else None
        for label in ("fixed", "unfiltered", "bracketed"):
            data = record[label]
            row[f"{key}_{label}_percent"] = data[key]["reduction_percent"] if data else None
    return {k: round(v, 8) if isinstance(v, float) else v for k, v in row.items()}


def check_rows(rows, expected):
    with expected.open(encoding="utf8", newline="") as stream:
        saved = {r["flight"]: r for r in csv.DictReader(stream)}
    for row in rows:
        flight = row["flight"]
        ref = saved[flight]
        if set(row) != set(ref):
            raise ValueError("Unexpected benchmark columns")
        for key, value in row.items():
            if key.endswith(("_percent", "_m")) and value is not None:
                tol = 0.02 if key.endswith("_percent") else 1e-5
                np.testing.assert_allclose(value, float(ref[key]), rtol=0, atol=tol,
                                           err_msg=f"{flight} {key}")
            elif ref[key] != ("" if value is None else str(value)):
                raise ValueError(f"{flight} {key}: {value} != {ref[key]}")


def write_report(out, records):
    template = Path(__file__).with_name("miluv_suite.html").read_text(encoding="utf8")
    data = json.dumps(records, allow_nan=False, separators=(",", ":")).replace("<", r"\u003c")
    (out / "index.html").write_text(template.replace("__FLIGHTS__", data), encoding="utf8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ("bench", "cli", "cache", "out"):
        parser.add_argument(key, type=Path)
    parser.add_argument("--flight", action="append", choices=FLIGHTS, help="repeat to select flights")
    parser.add_argument("--expect", type=Path, help="check selected rows of a recorded suite.csv")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=False)
    rows = []
    records = []
    for flight in dict.fromkeys(args.flight or FLIGHTS):
        folder = args.out / flight
        record = solve(args.bench.resolve(), args.cli.resolve(), args.cache, folder, flight)
        dump(folder / "record.json", record)
        records.append(record)
        rows.append(summary_row(record))
        print(f"{flight}: {record['valid']}/{record['air_ticks']}", flush=True)
    with (args.out / "suite.csv").open("w", newline="", encoding="utf8") as stream:
        writer = csv.DictWriter(stream, fieldnames=rows[0], lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    if args.expect:
        check_rows(rows, args.expect)
    write_report(args.out, records)
    valid = [row for row in rows if row["valid"]]
    print(f"Scored {len(valid)} of {len(rows)} flights")
    for key in KEYS:
        if valid:
            drops = np.array([row[key + "_reduction_percent"] for row in valid])
            print(f"{key}: {sum(drops > 0)}/{len(valid)} improved, median {np.median(drops):.2f}%")


if __name__ == "__main__":
    main()
