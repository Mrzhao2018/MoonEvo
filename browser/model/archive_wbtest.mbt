///|
fn archive_mark(name : String, lo : String, hi : String) -> Json {
  { "name": name, "kind": "issue", "note": "", "segment_ns": [lo, hi] }
}

///|
test "annotation roundtrip preserves Int64 extremes, adjacent ticks and Unicode names" {
  let first = "-9223372036854775808"
  let last = "9223372036854775807"
  let input : Json = [
    archive_mark("\u{FEFF}起飞\u{3000}", first, "-000"),
    archive_mark("短暂停顿", "9007199254740992", "9007199254740993"),
    archive_mark("终点", last, last),
  ]
  let expected : Json = [
    archive_mark("起飞", first, "0"),
    archive_mark("短暂停顿", "9007199254740992", "9007199254740993"),
    archive_mark("终点", last, last),
  ]
  assert_eq(model_marks(input), expected)
  assert_eq(model_marks(expected), expected)
}

///|
test "duplicate annotations are detected only after exact name and time normalization" {
  let first = archive_mark("A", "0", "3")
  for
    second in [
      archive_mark("\u{00A0}A ", "1", "2"),
      archive_mark("B", "-0", "003"),
      archive_mark("B", "9007199254740993", "9007199254740992"),
    ] {
    assert_true(
      (Some(model_marks([first, second])) catch { _ => None }) is None,
    )
  }
  let marks = Array::makei(32, i => {
    archive_mark(i.to_string(), "0", i.to_string())
  })
  assert_eq(model_marks(Json::array(marks)), Json::array(marks))
  marks.push(archive_mark("extra", "0", "32"))
  assert_true(
    (Some(model_marks(Json::array(marks))) catch { _ => None }) is None,
  )
}

///|
test "marker timestamps reject non-decimal syntax, coercion and Int64 overflow" {
  let invalid : Array[Json] = [
    "1_0", "1e2", "1.0", "", "-", "+1", "１", " 12", "1\n", "00-2", "-9223372036854775809",
    "9223372036854775808", "00000000000000000000", 123, null,
  ]
  for value in invalid {
    assert_true((Some(archive_mark_ns(value)) catch { _ => None }) is None)
  }
}

///|
test "legacy project intervals compare signed integer strings beyond JS precision" {
  assert_true(archive_segment(["-000010", "-9"]))
  assert_true(archive_segment(["-00", "0"]))
  assert_true(archive_segment(["-1", "0000"]))
  assert_true(
    archive_segment(["99999999999999999999", "100000000000000000000"]),
  )
  assert_false(archive_segment(["-1", "-02"]))
  assert_false(archive_segment(["9007199254740993", "9007199254740992"]))
  assert_false(archive_segment(["+", "0"]))
  assert_false(archive_segment([0, "1"]))
  assert_false(archive_segment(["0", "1", "2"]))
}

///|
test "project thresholds retain legacy numeric grammar without nonfinite values" {
  for s in ["1e-9", " +.5 ", "0xAF", "0B010", "0o77"] {
    assert_true(archive_threshold(s))
  }
  for
    s in [
      "0x00", "0B", "0o8", "0x2p3", "+0xff", "-1", "1_0", "NaN", "9e-10", "1e999",
    ] {
    assert_false(archive_threshold(s))
  }
}

///|
fn archive_fixture() -> Json {
  {
    "type": "fleet",
    "name": " 观察 ",
    "note": "保持原样 ",
    "request": {
      "format": "csv",
      "estimate_format": "",
      "alignment": "shared",
      "tolerance_ns": "0",
      "threshold_m": "1e-9",
      "rotation": "",
      "offset_ns": "-7",
      "sync_mode": "",
      "interpolate_ns": "",
      "demo": "tetra",
      "miluv": {},
      "algorithms": [],
      "compare": [],
    },
    "names": {
      "reference": "r.csv",
      "estimate": "e.csv",
      "config": "team.json",
      "extra": 1,
    },
    "view": {
      "metric": "shared:A",
      "limit": "0.1",
      "index": 5,
      "member": "A",
      "panel": "matrix",
      "pairKey": "B|A",
      "pairType": "angle",
      "debug": true,
    },
    "choices": {
      "format": ["csv"],
      "estimate_format": [""],
      "alignment": ["shared"],
      "rotation": [""],
      "sync_mode": [""],
      "pairType": ["angle", "distance"],
    },
  }
}

///|
test "archived fleet restores known options and never forwards worker commands" {
  let expected : Json = {
    "type": "fleet",
    "name": "观察",
    "note": "保持原样 ",
    "request": {
      "format": "csv",
      "estimate_format": "",
      "alignment": "shared",
      "tolerance_ns": "0",
      "threshold_m": "1e-9",
      "rotation": "",
      "offset_ns": "-7",
      "sync_mode": "",
      "interpolate_ns": "",
    },
    "names": {
      "reference": "r.csv",
      "estimate": "e.csv",
      "config": "team.json",
    },
    "view": {
      "metric": "shared:A",
      "limit": "0.1",
      "index": 5,
      "member": "A",
      "panel": "matrix",
      "pairKey": "B|A",
      "pairType": "angle",
    },
  }
  assert_eq(model_archive(archive_fixture()), expected)
}

///|
test "archive rejects stale selectors, invalid pairs, unsafe indices and invalid thresholds" {
  let cases : Array[(String, String, Json)] = [
    ("view", "index", 0.25),
    ("view", "index", -1),
    ("view", "index", 9007199254740992.0),
    ("view", "pairType", "unsupported"),
    ("view", "pairKey", "A|B|C"),
    ("view", "pairKey", "A:1|B"),
    ("view", "pairKey", "A|"),
    ("request", "alignment", "all"),
    ("request", "threshold_m", "NaN"),
    ("request", "threshold_m", "1_0"),
    ("request", "threshold_m", "1e-10"),
    ("request", "threshold_m", "1e999"),
    ("names", "config", ""),
  ]
  for c in cases {
    let (table, key, value) = c
    let item = archive_fixture()
    guard item is Object(fields) && fields[table] is Object(group) else {
      fail("fixture")
    }
    group[key] = value
    assert_true((Some(model_archive(item)) catch { _ => None }) is None)
  }
}

///|
test "algorithm archive preserves ordered labels and eval window without restoring single-run options" {
  let multi : Json = {
    "type": "multi",
    "name": "A vs B",
    "note": "",
    "names": { "reference": "ref.tum", "estimate": "ignored.tum" },
    "view": { "index": 0, "metric": "raw_m", "origin": "-2", "member": "B" },
    "request": {
      "format": "tum",
      "estimate_format": "tum",
      "alignment": "se3",
      "tolerance_ns": "0",
      "algorithms": [{ "label": "B", "text": "discard" }, { "label": "A" }],
      "eval_ns": ["9007199254740992", "9007199254740993"],
    },
    "choices": {
      "raceRefType": ["tum"],
      "raceEstType": ["tum"],
      "raceFit": ["se3"],
    },
  }
  guard model_archive(multi)
    is { "view": view, "request": Object(q), "names": names, .. } else {
    fail("missing result")
  }
  assert_eq(names, { "reference": "ref.tum" })
  assert_eq(view, { "index": 0, "metric": "raw_m", "origin": "-2" })
  assert_eq(q["algorithms"], [{ "label": "B" }, { "label": "A" }])
  assert_eq(q["eval_ns"], ["9007199254740992", "9007199254740993"])
  guard multi is { "view": Object(v), .. } else { fail("fixture") }
  v["annotations"] = []
  assert_true((Some(model_archive(multi)) catch { _ => None }) is None)
}
