"""Sensor-only inputs for the MILUV v1 default_3_random_0 range benchmark."""
from bisect import bisect_left
import csv
from decimal import Decimal
from itertools import combinations
import math
from operator import index


# Calibration from DECAR's MILUV devkit, MIT (see third_party/miluv/LICENSE).
# https://github.com/decargroup/miluv/tree/399ad46f4e6e88c3c98b40aae33fe8e2c6719cff/config
# experiments.csv selects constellation "0" from uwb/anchors.yaml. Units: m.
ANCHORS = {
    0: (3.273827392578125, 3.46404736328125, 1.8093309326171875),
    1: (3.186386962890625, 0.27394485473632812, 1.5884853515625),
    2: (2.850500244140625, -2.923056884765625, 1.89742041015625),
    3: (-2.497634521484375, -3.5018203125, 1.7730911865234375),
    4: (-2.95793310546875, 0.6128419189453125, 1.65714208984375),
    5: (-2.734676513671875, 3.65854248046875, 1.890254638671875),
}
ROBOTS = ("ifo001", "ifo002", "ifo003")
# uwb/tags.yaml: owner index and tag arm resolved in its robot's body frame.
TAGS = {
    10: (0, 0.13189, -0.17245, -0.05249),
    11: (0, -0.17542, 0.15712, -0.05307),
    20: (1, 0.16544, -0.15085, -0.03456),
    21: (1, -0.15467, 0.16972, -0.01680),
    30: (2, 0.16685, -0.18113, -0.05576),
    31: (2, -0.13485, 0.15468, -0.05164),
}
HEIGHT_BIAS = (-0.0924, -0.0088, -0.1207)  # height/bias.yaml
HALF_WINDOW_NS = 500_000_000
MAX_HEIGHT_GAP_NS = 100_000_000


def _rows(path, *fields):
    # The original ranging CSV also has ground-truth and bias columns.
    # Project to the measurement fields before any filtering or calculation.
    with path.open(encoding="utf8", newline="") as stream:
        reader = csv.reader(stream)
        header = next(reader, [])
        columns = [header.index(f) for f in ("timestamp", *fields)]
        for row in reader:
            t = int((Decimal(row[columns[0]]) * 10**9).to_integral_value())
            yield (t, *(row[i] for i in columns[1:]))


def _positive(value):
    x = float(value)
    if not math.isfinite(x) or x <= 0:
        raise ValueError(f"invalid MILUV range {value}")
    return x


def _height_at(path, bias, stats):
    times, heights = [], []
    for t, value in _rows(path, "range"):
        if times and t <= times[-1]:
            raise ValueError(f"non-increasing height timestamp in {path}")
        times.append(t)
        heights.append(_positive(value) - bias)

    def sample(t):
        j = bisect_left(times, t)
        if j < len(times) and times[j] == t:
            return heights[j]
        if j == 0 or j == len(times):
            raise ValueError(f"height extrapolation at {t} ns in {path}")
        dt = times[j] - times[j-1]
        if dt > MAX_HEIGHT_GAP_NS:
            raise ValueError(f"height gap of {dt} ns at {t} ns in {path}")
        stats["height_bracket_max_ns"] = max(stats["height_bracket_max_ns"], dt)
        return heights[j-1] + (heights[j] - heights[j-1]) * ((t - times[j-1]) / dt)

    return sample


def prepare(paths, ticks):
    """Build observations and audit counts without loading any motion-capture files."""
    ticks = [index(t) for t in ticks]
    if not ticks or any(a >= b for a, b in zip(ticks, ticks[1:])):
        raise ValueError("expected increasing evaluation ticks in ns")
    start, stop = ticks[0] - HALF_WINDOW_NS, ticks[-1] + HALF_WINDOW_NS
    by_robot = {r: dict(anchor_ranges=0, peer_ranges=0, recipient_copies=0,
                        height_bracket_max_ns=0) for r in ROBOTS}
    by_pair = {a + "|" + b: 0 for a, b in combinations(ROBOTS, 2)}
    height = [_height_at(paths[r]["height"], HEIGHT_BIAS[i], by_robot[r])
              for i, r in enumerate(ROBOTS)]

    def endpoint(tag, t):
        if tag in ANCHORS:
            robot = -1
            x, y, z = ANCHORS[tag]
        else:
            robot, x, y, arm_z = TAGS[tag]
            # The planar solver rotates x,y by yaw. Use height at the actual
            # ranging instant, including for the other robot on a peer link.
            z = height[robot](t) + arm_z
        return {"robot": robot, "offset": {"x": x, "y": y, "z": z}}

    ranges = []
    seen = set()
    for i, r in enumerate(ROBOTS):
        counts = by_robot[r]
        for t, src, dst, value in _rows(paths[r]["uwb_range"], "from_id", "to_id", "range"):
            if not start <= t < stop:
                continue
            a, b = int(src), int(dst)
            if a not in TAGS or (b not in TAGS and b not in ANCHORS):
                raise ValueError(f"unknown MILUV ranging link {a} -> {b}")
            # preprocess/process_uwb.py saves inter-robot exchanges at both
            # endpoints. Only the initiator contributes a measurement.
            if TAGS[a][0] != i:
                if b not in TAGS or TAGS[b][0] != i:
                    raise ValueError(f"unrelated ranging link {a} -> {b} for {r}")
                counts["recipient_copies"] += 1
                continue
            key = (t, a, b)
            if key in seen:
                raise ValueError(f"duplicate initiated measurement {key}")
            seen.add(key)
            if b in ANCHORS:
                counts["anchor_ranges"] += 1
            else:
                j = TAGS[b][0]
                if i == j:
                    raise ValueError(f"same-robot ranging link {a} -> {b}")
                by_pair["|".join(sorted((r, ROBOTS[j])))] += 1
                counts["peer_ranges"] += 1
            ranges.append(dict(time=str(t), a=endpoint(a, t), b=endpoint(b, t),
                               distance=_positive(value)))
    ranges.sort(key=lambda row: int(row["time"]))
    packet = {"ticks": [dict(time=str(t), heights=[h(t) for h in height]) for t in ticks],
              "ranges": ranges}
    stats = {"ticks": len(ticks), "window_ns": [str(start), str(stop)],
             "ranges": len(ranges), "anchor_ranges": len(ranges) - sum(by_pair.values()),
             "peer_ranges": sum(by_pair.values()), "by_robot": by_robot, "by_pair": by_pair}
    return packet, stats
