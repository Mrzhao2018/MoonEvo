///|
test "segment targets preserve pair direction and team member order" {
  let targets = model_spans({
    "catalog": ["raw:A", "raw:B", "raw:team", "distance_abs:B|A"],
    "members": ["B", "A"],
  })
  assert_eq(targets, {
    "raw": { "A": ["raw:A"], "B": ["raw:B"], "team": ["raw:B", "raw:A"] },
    "distance_abs": { "B|A": ["distance_abs:B|A"] },
  })
  // Single-robot team metrics duplicate the member and are not selectable.
  let solo = model_spans({ "catalog": ["raw:A", "raw:team"], "members": ["A"] })
  assert_eq(solo, { "raw": { "A": ["raw:A"] } })
}

///|
test "peak navigation breaks ties by exact nanoseconds, then member order" {
  let keys = ["raw:3", "raw:2", "raw:1"]
  let lo = 1700000000000000000L
  let early : Json = { "abs": 2, "first_ns": "1700000000000000001" }
  let late : Json = { "abs": 2, "first_ns": "1700000000000000002" }
  let peak = span_peak(keys, [late, early, early], lo, lo + 2)
  assert_eq(peak, {
    "key": "raw:2",
    "abs": 2,
    "first_ns": "1700000000000000001",
  })
  let big : Json = { "abs": 3, "first_ns": "1700000000000000002" }
  assert_true(
    span_peak(keys, [early, @json.null, big], lo, lo + 2)
    is { "key": "raw:1", "abs": 3, .. },
  )
}

///|
test "a non-first baseline uses the selected statistic and closed bounds" {
  let result = model_spans({
    "baseline": 1,
    "statistic": "p95",
    "keys": ["raw:A"],
    "segments": [
      {
        "segment_ns": ["-1", "0"],
        "stats": { "total": 2, "valid": 1, "p95": 0, "rmse": 0 },
        "peaks": [{ "abs": 0, "first_ns": "-1" }],
      },
      {
        "segment_ns": ["-4", "-1"],
        "stats": { "total": 4, "valid": 4, "p95": 3, "rmse": 2 },
        "peaks": [{ "abs": 4, "first_ns": "-1" }],
      },
    ],
  })
  assert_true(
    result
    is {
      "overlap": true,
      "missing": false,
      "maximum": 3,
      "rows": [
        {
          "value": 0,
          "delta": -3,
          "coverage": 0.5,
          "peak": { "abs": 0, .. },
          ..
        },
        { "value": 3, "delta": 0, "coverage": 1, .. },
      ],
      ..
    },
  )
}

///|
test "missing baseline suppresses every delta and empty support has no coverage" {
  let result = model_spans({
    "baseline": 0,
    "statistic": "maximum",
    "keys": ["rpe:A"],
    "segments": [
      {
        "segment_ns": ["1700000000000000000", "1700000000000000000"],
        "stats": { "total": 0, "valid": 0, "maximum": @json.null },
        "peaks": [@json.null],
      },
      {
        "segment_ns": ["1700000000000000001", "1700000000000000004"],
        "stats": { "total": 3, "valid": 3, "maximum": 5 },
        "peaks": [{ "abs": 5, "first_ns": "1700000000000000003" }],
      },
      {
        "segment_ns": ["-10", "-5"],
        "stats": { "total": 5, "valid": 0, "maximum": @json.null },
        "peaks": [@json.null],
      },
    ],
  })
  assert_true(
    result
    is {
      "overlap": false,
      "missing": true,
      "missing_base": true,
      "rows": [
        { "value": Null, "delta": Null, "coverage": Null, "peak": Null, .. },
        { "value": 5, "delta": Null, .. },
        { "coverage": 0, "value": Null, "delta": Null, .. },
      ],
      ..
    },
  )
}

///|
test "reject stale peak metadata that would navigate outside a selection" {
  let peak : Json = { "abs": 1, "first_ns": "9" }
  for candidates in [[peak], [peak, @json.null]] {
    let result = Some(span_peak(["raw:A"], candidates, 10L, 11L)) catch {
      _ => None
    }
    assert_true(result is None)
  }
}
