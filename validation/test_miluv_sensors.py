"""Offline checks for the sensor-only MILUV data path. No dataset required."""
from io import StringIO
import json
from types import SimpleNamespace
import unittest

from miluv_sensors import prepare


def csv_file(text):
    return SimpleNamespace(open=lambda **kwargs: StringIO(text))


def uwb(rows=""):
    return csv_file("timestamp,from_id,to_id,range\n" + rows)


class SensorTests(unittest.TestCase):
    def setUp(self):
        self.paths = {
            name: {"height": csv_file("timestamp,range\n0,1\n0.1,2\n"), "uwb_range": uwb()}
            for name in ("ifo001", "ifo002", "ifo003")
        }

    def test_ground_truth_columns_cannot_change_observations(self):
        first = self.paths["ifo001"]
        first["uwb_range"] = uwb("0.05,10,0,2.1\n")
        expected = prepare(self.paths, [50_000_000])
        first["uwb_range"] = csv_file(
            "range,gt_range,bias,from_id,r_iw_a_ifo001,to_id,q_ai_ifo001,timestamp\n"
            "2.1,999,nan,10,invalid,0,invalid,0.05\n"
        )
        self.assertEqual(prepare(self.paths, [50_000_000]), expected)
        json.dumps(expected, allow_nan=False)

    def test_count_initiator_only_and_interpolate_at_measurement_time(self):
        self.paths["ifo001"]["uwb_range"] = uwb("0.05,10,20,2.1\n0.05,11,0,2.3\n")
        self.paths["ifo002"]["uwb_range"] = uwb("0.05,10,20,2.1\n0.025,20,10,2.7\n")
        packet, stats = prepare(self.paths, [100_000_000])
        self.assertEqual(stats["by_robot"]["ifo002"]["recipient_copies"], 1)
        self.assertEqual(stats["by_pair"]["ifo001|ifo002"], 2)
        self.assertEqual(stats["anchor_ranges"], 1)
        self.assertEqual([r["time"] for r in packet["ranges"]], ["25000000", "50000000", "50000000"])
        link = packet["ranges"][1]
        self.assertAlmostEqual(link["a"]["offset"]["z"], 1.5 + 0.0924 - 0.05249)
        self.assertAlmostEqual(link["b"]["offset"]["z"], 1.5 + 0.0088 - 0.03456)
        self.assertAlmostEqual(packet["ticks"][0]["heights"][2], 2 + 0.1207)
        self.assertEqual(packet["ranges"][2]["b"]["robot"], -1)

    def test_half_open_time_window(self):
        for robot in self.paths.values():
            robot["height"] = csv_file("timestamp,range\n0,1\n0.5,1\n1,1\n")
        self.paths["ifo001"]["uwb_range"] = uwb("0,10,0,1\n1,10,0,2\n")
        packet, _ = prepare(self.paths, [500_000_000])
        self.assertEqual([r["time"] for r in packet["ranges"]], ["0"])

    def test_no_height_extrapolation_or_interpolation_over_100_ms(self):
        for tick in (-1, 100_000_001):
            with self.assertRaisesRegex(ValueError, "extrapolation"):
                prepare(self.paths, [tick])
        self.paths["ifo002"]["height"] = csv_file("timestamp,range\n0,1\n0.100000001,2\n")
        self.paths["ifo001"]["uwb_range"] = uwb("0.05,10,20,2.1\n")
        with self.assertRaisesRegex(ValueError, "height gap"):
            prepare(self.paths, [0])

    def test_invalid_ranges_links_and_duplicate_initiations(self):
        for rows in ("0.05,10,0,nan\n", "0.05,10,0,0\n", "0.05,10,99,1\n",
                     "0.05,10,11,2\n", "0.05,20,30,2\n", "0.05,11,0,2\n" * 2):
            self.paths["ifo001"]["uwb_range"] = uwb(rows)
            with self.subTest(rows=rows), self.assertRaises(ValueError):
                prepare(self.paths, [50_000_000])


if __name__ == "__main__":
    unittest.main()
