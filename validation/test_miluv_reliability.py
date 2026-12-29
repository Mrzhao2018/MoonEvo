"""Offline coverage, geometry, warning and retrospective labeling invariants."""
import csv
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

import numpy as np

from miluv_reliability import Flag, observation_flags, write_flight, write_dashboard
from miluv_windows import Windows, projected_strength, peak_heights, windows


def grid_fixture():
    shape = (5, 3)
    grid = Windows(np.full(shape, 5), np.full(shape, -20), np.full(shape, 20),
                   np.ones(shape, dtype=bool), np.ones(shape), np.ones(shape))
    grid.first[0, 0] = 0
    grid.xy_min[0] = [0.0, 0.2, 0.19]
    grid.peak[1, 1] = 3.
    grid.count[2, 0] = 0
    grid.ready[2, 0] = False
    grid.xy_min[2] = np.nan
    grid.last[4, 1] = -1
    return grid


class ReliabilityTests(unittest.TestCase):
    def test_half_open_ranges_and_inclusive_peak_padding(self):
        ticks = np.array([0], dtype=np.int64)
        ns = np.array([-600000001, -600000000, 0, 600000000, 600000001])
        values = np.array([10., 3., 1., 2., 12.])
        peaks = peak_heights([(ns, values), (ns, values[::-1]), (ns, values)], ticks)
        np.testing.assert_equal(peaks, [[3., 3., 3.]])
        links = [dict(time=str(t), a=dict(robot=0), b=dict(robot=-1))
                 for t in (-500000000, 500000000)]
        grid = windows(dict(ranges=links), ticks, peaks)
        np.testing.assert_equal(grid.count, [[1, 0, 0]])
        np.testing.assert_equal(grid.one_sided, [[True, False, False]])
        self.assertEqual(grid.last[0, 0], -500000000)

    def test_geometry_symmetric_and_collinear(self):
        links = []
        for t in (-200000000, 200000000):
            for x in (-.1, .1):
                for dx, dy in ((1, 0), (0, 1)):
                    links.append(dict(time=str(t), a=dict(offset=dict(x=x, y=0, z=1)),
                                      b=dict(offset=dict(x=x+dx, y=dy, z=1))))
        args = (np.array([0]), np.zeros((1, 2)), np.zeros((1, 3)))
        np.testing.assert_allclose(projected_strength(links, *args), [2.])
        for r in links:
            r["b"]["offset"].update(x=2., y=0.)
        np.testing.assert_equal(projected_strength(links, *args), [0.])

    def test_warnings_need_no_truth(self):
        grid = grid_fixture()
        flags = observation_flags(grid)
        np.testing.assert_equal(flags[0], [Flag.ONE_SIDED | Flag.WEAK_XY, 0, Flag.WEAK_XY])
        np.testing.assert_equal(flags[1], [16, 24, 16])
        np.testing.assert_equal(flags[2], [65, 1, 1])
        self.assertEqual(flags[4, 1], Flag.ONE_SIDED)
        grid.xy_min[3, 1] = np.nan
        with self.assertRaises(ValueError):
            observation_flags(grid)

    def test_unsupported_missing_and_spikes_are_not_zero_errors(self):
        grid = grid_fixture()
        flags = observation_flags(grid)
        valid = np.array([True, True, False, True])
        a = np.zeros((4, 3))
        a[3, 1] = 0.8  # a warning where cooperation helps
        b = np.array([[.5, .1, .09], [42., 50., 1.], [20., 80., 1.], [0, 0, 0]])
        modes = [dict(position=e) for e in (a, b)]
        with TemporaryDirectory() as folder:
            path = Path(folder)
            row, view = write_flight(path, "test", np.arange(5)*100_000_000, np.ones(5, bool),
                                     grid, flags, valid, modes)
            with (path / "reliability.csv").open(encoding="utf8", newline="") as f:
                rows = list(csv.DictReader(f))
            write_dashboard(path, [view])
            self.assertNotIn("__RELIABILITY__", (path / "reliability.html").read_text(encoding="utf8"))
        self.assertEqual(len(rows), 15)
        self.assertEqual(rows[0]["regression_10cm"], "1")
        self.assertEqual(rows[3]["scored"], "0")
        self.assertEqual(rows[3]["cooperative_error_m"], "42.0")
        self.assertEqual(rows[3]["regression_10cm"], "")
        self.assertEqual(rows[6]["first_dt_ns"], "")
        self.assertEqual(rows[6]["xy_min"], "")
        self.assertEqual(rows[9]["flags"], "NO_TRUTH")
        self.assertEqual(rows[9]["delta_m"], "")
        self.assertEqual(flags[3, 0], 0)
        self.assertEqual(row["scored_samples"], 6)
        self.assertEqual(row["warned"], 3)
        self.assertEqual(row["regressions"], 2)
        self.assertEqual(row["warned_regressions"], 1)
        self.assertEqual(row["warned_severe"], 1)
        self.assertEqual(row["warned_improvements"], 1)
        self.assertAlmostEqual(row["cooperative_rmse_m"], np.sqrt((.5**2+.1**2+.09**2)/6))
        self.assertAlmostEqual(row["fallback_rmse_m"], np.sqrt((.8**2+.1**2)/6))
        self.assertEqual(row["worst_robot"], "ifo001")
        self.assertEqual(row["worst_t_ns"], 0)
        self.assertEqual(view["rows"][9][8:], [None, None])
        json.dumps(view, allow_nan=False)

    def test_all_unsupported_no_worst_case(self):
        ticks = np.array([0], dtype=np.int64)
        grid = windows(dict(ranges=[]), ticks, np.ones((1, 3)))
        with TemporaryDirectory() as folder:
            row, view = write_flight(Path(folder), "sparse", ticks, np.array([True]), grid,
                                     observation_flags(grid))
        self.assertEqual(row["scored_samples"], 0)
        self.assertIsNone(row["worst_delta_m"])
        self.assertIsNone(row["fallback_rmse_m"])
        self.assertEqual(view["rows"][0], [0., 1, 0, None, None, None, 1., 65, None, None])


if __name__ == "__main__":
    unittest.main()
