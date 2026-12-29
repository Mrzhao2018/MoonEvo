"""Offline checks of the multi-flight protocol, independent of the downloaded CSVs."""
from itertools import combinations
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

import numpy as np

from miluv_fetch import FLIGHTS, anchors
from miluv_score import _axis
from miluv_suite import airborne_grid, compare, KEYS, reference, ROBOTS, STEP
from miluv_windows import HEIGHT_LIMIT_M, windows


class FlightTests(unittest.TestCase):
    def test_complete_dual_tag_catalog_and_anchor_rank(self):
        self.assertEqual(len(FLIGHTS), 15)
        self.assertEqual({f["layout"] for f in FLIGHTS.values()}, {"0", "0b", "1", "2", "2b"})
        for name, record in FLIGHTS.items():
            self.assertEqual(name.split("_")[-1], record["layout"])
            self.assertEqual(sorted(record["sha256"]), list(ROBOTS))
            for fields in record["sha256"].values():
                self.assertEqual(set(fields), {"mocap", "height", "uwb_range"})
                for digest in fields.values():
                    self.assertRegex(digest, "^[0-9a-f]{64}$")
            fixed = anchors(name)
            self.assertEqual(sorted(fixed), list(range(6)))
            for triple in combinations(fixed.values(), 3):
                area = np.linalg.det([[x, y, 1] for x, y, _ in triple])
                self.assertGreater(abs(area), 1e-6)

    def test_window_support_and_optional_bracketing(self):
        def link(i, n):
            return dict(time=str(n*STEP), distance=1,
                        a=dict(robot=i, offset=dict(x=n % 2, y=0)),
                        b=dict(robot=-1, offset=dict(x=n % 3, y=n % 2)))

        rows = [link(i, n) for n in range(5) for i in range(3)]
        ticks = np.array([-1, 0, 2, 5, 6], dtype=np.int64)*STEP
        peaks = np.ones((len(ticks), 3))
        grid = windows(dict(ranges=rows), ticks, peaks)
        np.testing.assert_equal(grid.supported, [False, True, True, True, False])
        np.testing.assert_equal(grid.bracketed, [False, False, True, False, False])
        self.assertFalse(windows(dict(ranges=rows[:-1]), ticks, peaks).supported.any())
        for row in rows:
            row["a"]["offset"]["x"] = 0
        self.assertFalse(windows(dict(ranges=rows), ticks, peaks).supported.any())

    def test_shared_air_envelope_and_range_spike(self):
        with TemporaryDirectory() as directory:
            paths = {}
            for i, name in enumerate(ROBOTS):
                path = Path(directory) / name
                with path.open("w") as stream:
                    stream.write("timestamp,range\n")
                    for j in range(101):
                        h = 1.0 if 10 + 5*i <= j <= 90 - 5*i else 0.2
                        stream.write(f"{j/10},{12.0 if i == 0 and j == 50 else h}\n")
                paths[name] = dict(height=path)
            ticks, air, fixed, peaks = airborne_grid(paths)
            bad = (peaks >= HEIGHT_LIMIT_M).any(axis=1)
            np.testing.assert_equal(ticks[air], np.arange(30, 70)*STEP)
            np.testing.assert_equal(ticks[bad], np.arange(44, 57)*STEP)
            np.testing.assert_equal(ticks[fixed], np.arange(160, 440)*STEP)

    def test_truth_gap_removes_the_same_tick_for_all_robots(self):
        with TemporaryDirectory() as directory:
            paths = {}
            for i, name in enumerate(ROBOTS):
                paths[name] = Path(directory) / name
                with paths[name].open("w") as stream:
                    stream.write("timestamp,pose.position.x,pose.position.y,pose.position.z\n")
                    for j in (0, 75, 125 if i else 126, 200):
                        stream.write(f"{j/1000},{j},0,0\n")
            _, valid = reference(paths, np.arange(4, dtype=np.int64)*STEP)
            np.testing.assert_equal(valid, [True, False, True, False])

    def test_correct_pooling_and_no_score_when_unsupported(self):
        a = np.array([[3., 0., 0.], [0., 0., 4.], [5., 1., 1.]])
        modes = [{k: a*scale for k in KEYS} for scale in (1, 0.5)]
        self.assertIsNone(compare(modes, np.zeros(3, dtype=bool)))
        result = compare(modes, np.array([True, True, False]))["position"]
        self.assertAlmostEqual(result["anchors_rmse_m"], np.sqrt(25/6))
        self.assertAlmostEqual(result["reduction_percent"], 50)
        self.assertEqual(result["improved_ticks"], 2)
        ticks = np.array([160, 163], dtype=np.int64)*STEP
        self.assertEqual(len(_axis(ticks, True)), 2)
        with self.assertRaises(ValueError):
            _axis(ticks, False)


if __name__ == "__main__":
    unittest.main()
