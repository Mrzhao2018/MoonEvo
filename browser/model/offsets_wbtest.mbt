///|
test "milliseconds round trip the full signed nanosecond domain" {
  for
    (ns, text) in [
      (@int64.MIN_VALUE, "-9223372036854.775808"),
      (-1000500L, "-1.0005"),
      (-1L, "-0.000001"),
      (0L, "0"),
      (1L, "0.000001"),
      (@int64.MAX_VALUE, "9223372036854.775807"),
    ] {
    assert_eq(show_ms(ns), text)
    assert_eq(read_ms(text), ns)
  }
  assert_eq(read_ms(" +001.2 "), 1200000L)
  assert_eq(show_ms(read_ms("-0.000000")), "0")
  for
    bad in [
      "-9223372036854.775809", "9223372036854.775808", "0.0000001", ".1", "1.", "1e-6",
      "1_0", "+", "1.2.3", "１２",
    ] {
    assert_true((Some(read_ms(bad)) catch { _ => None }) is None)
  }
}

///|
test "offset grid includes both endpoints and admits 101 but not 102 candidates" {
  let grid = offset_grid(["-0.00005", "+0.00005", "0.000001", "15.000001"])
  let expected = Array::makei(101, i => (i - 50).to_string())
  assert_eq(grid, {
    "offsets_ns": @json.to_json(expected),
    "interpolate_ns": "15000001",
  })
  let invalid : Array[Json] = [
    ["-0.00005", "0.000051", "0.000001", ""],
    ["-2", "1", "2", ""],
    ["1", "2", "1", ""],
    ["0", "0", "1", ""],
    ["-1", "1", "0", ""],
    ["-1", "1", "1", "0"],
    ["-1", "1", "1", "-0.000001"],
  ]
  for inputs in invalid {
    assert_true((Some(offset_grid(inputs)) catch { _ => None }) is None)
  }
}

///|
test "large offset grids avoid overflow in the width and final increment" {
  let high = "9223372036854.775807"
  let low = "-9223372036854.775808"
  assert_eq(offset_grid([low, "0", "4611686018427.387904", ""]), {
    "offsets_ns": ["-9223372036854775808", "-4611686018427387904", "0"],
    "interpolate_ns": "",
  })
  assert_eq(offset_grid(["-" + high, high, high, ""]), {
    "offsets_ns": ["-9223372036854775807", "0", "9223372036854775807"],
    "interpolate_ns": "",
  })
  let huge : Json = [low, high, "0.000001", ""]
  assert_true((Some(offset_grid(huge)) catch { _ => None }) is None)
}

///|
test "default sweep radius follows the reference count and clamps to representable ticks" {
  let form : Json = {
    "count": 1,
    "estimates": 100,
    "nominal": false,
    "evo": false,
    "same_frame": true,
    "tolerance": "+2",
    "span": "3000000",
    "offset": "-1",
    "period": "10000000",
    "gap": "50000001",
  }
  guard form is Object(params) else { fail("missing offset form") }
  for (count, radius) in [(1, "10"), (6, "10"), (7, "20"), (1000, "60")] {
    params["count"] = @json.to_json(count)
    assert_eq(offset_defaults(form), {
      "min": "-" + radius,
      "max": radius,
      "step": "10",
      "gap": "50.000001",
      "current": "-0.000001",
      "tolerance": "0.000002",
      "span": "3",
    })
  }
  let blocked : Array[(String, Json)] = [
    ("count", 0),
    ("estimates", 0),
    ("nominal", true),
    ("evo", true),
    ("same_frame", false),
    ("tolerance", "-1"),
    ("span", "1.5"),
    ("gap", "+0"),
    ("period", "0"),
  ]
  for (key, invalid) in blocked {
    let copy = params.copy()
    copy[key] = invalid
    assert_true(
      offset_defaults(Json::object(copy)) is { "reason": String(_), .. },
    )
  }
  params["period"] = "9223372036854775807"
  assert_true(
    offset_defaults(form)
    is { "min": "-9223372036854.775807", "max": "9223372036854.775807", .. },
  )
  // Quality reports use UInt64 for intervals spanning both sides of epoch.
  params["period"] = "18446744073709551615"
  assert_true(
    offset_defaults(form) is { "step": "1", "min": "-6", "max": "6", .. },
  )
}

///|
// The candidate-specific errors deliberately favour the first row. Only
// common-support errors may be used for ranking.
fn offset_result(
  scores : Array[Json],
  common : Int32,
  total : Int32,
  base~ : String = "0",
  gap~ : String = "7",
  zero~ : Int32 = 1,
) -> Json raise {
  let rows : Array[Json] = Array::makei(scores.length(), i => {
    "offset_ns": (i - zero).to_string(),
    "common_rmse_m": scores[i],
    "rmse_m": i,
  })
  offset_review({
    "rows": rows,
    "common": common,
    "total": total,
    "base": base,
    "gap": gap,
    "original": "+0007",
  })
}

///|
test "no common observations produce no rank and zero RMSE still ranks" {
  assert_true(
    offset_result([null, null, null], 0, 4)
    is {
      "baseline": 1,
      "count": 0,
      "best": Null,
      "boundary": false,
      "sparse": false,
      ..
    },
  )
  assert_true(
    offset_result([0, 0, 0], 2, 2)
    is {
      "best": Null,
      "count": 3,
      "peak": 1,
      "boundary": false,
      "sparse": true,
      ..
    },
  )
  assert_true(
    offset_result([2, 0, 1], 3, 6)
    is {
      "best": 1,
      "count": 1,
      "peak": 2,
      "boundary": false,
      "sparse": false,
      ..
    },
  )
}

///|
test "near ties compare every score to the global minimum with absolute and relative tolerances" {
  // Adjacent scores are within the tolerance of each other, but the first
  // score is outside the inclusive 1e-12 absolute floor around zero.
  assert_true(
    offset_result([1.5e-12, 1.0e-12, 0], 5, 6)
    is { "count": 2, "best": Null, "boundary": false, .. },
  )
  assert_true(
    offset_result([10.0, 10.000000000009, 10.000000000011], 5, 6)
    is { "count": 2, "best": Null, .. },
  )
}

///|
test "review separates relative labels from exact total offsets and flags sparse boundary wins" {
  let result = offset_result([2, 1, 0], 3, 7, base="9223372036854775806")
  assert_true(
    result
    is {
      "best": 2,
      "baseline": 1,
      "boundary": true,
      "sparse": true,
      "gapChanged": false,
      "labels": ["-0.000001", "0", "0.000001"],
      "totals": [
        "9223372036854775805",
        "9223372036854775806",
        "9223372036854775807",
      ],
      ..
    },
  )
  assert_true(
    offset_result([1, 0], 3, 3, base="-9223372036854775807", gap="0")
    is {
      "totals": ["-9223372036854775808", "-9223372036854775807"],
      "gapChanged": true,
      ..
    },
  )
}

///|
test "invalid scan summaries cannot produce an applicable offset" {
  for base in ["9223372036854775807", "-9223372036854775808"] {
    assert_true(
      (Some(offset_result([2, 1, 0], 3, 7, base~)) catch { _ => None }) is None,
    )
  }
  assert_true(
    (Some(offset_result([1, 2], 3, 4, zero=2)) catch { _ => None }) is None,
  )
  assert_true(
    (Some(offset_result([1, null], 3, 4)) catch { _ => None }) is None,
  )
}
