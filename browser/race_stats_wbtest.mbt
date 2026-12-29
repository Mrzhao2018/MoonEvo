///|
// Enter through the same CSV request as the import dialog. Missing rows
// must be excluded by compare_tracks, not filled or intersected a second time.
fn race_csv(
  truth : Array[Double],
  estimates : Array[Array[Double?]],
  window~ : Array[String] = [],
) -> Json raise {
  let csv = fn(xs : Array[Double?]) {
    let rows = ["t_ns,robot_id,x,y,z"]
    for i, x in xs {
      if x is Some(value) {
        rows.push("\{i},A,\{value},0,0")
      }
    }
    rows.join("\n")
  }
  let algorithms : Array[Json] = []
  for i, xs in estimates {
    algorithms.push({ "label": "run-\{i}", "text": csv(xs) })
  }
  let request : Json = {
    "format": "csv",
    "estimate_format": "csv",
    "alignment": "none",
    "reference": csv(truth.map(x => Some(x))),
    "algorithms": @json.to_json(algorithms),
    "eval_ns": @json.to_json(window),
  }
  let response = run(request.stringify())
  guard response is { "race_stats": { "raw_m": metric, .. }, .. } else {
    fail("missing comparison statistics")
  }
  metric
}

///|
test "comparison uses common rows for peaks and distributions, all rows for plot scale" {
  let reference = [0.0, 0, 3, 3, 6, 6, 6]
  let estimates : Array[Array[Double?]] = [
    [Some(4), Some(90), Some(3), Some(11), Some(8), Some(14), Some(12)],
    [Some(1), None, Some(4), Some(4), Some(7), Some(7), Some(7)],
    [Some(1), Some(1), Some(4), Some(4), Some(7), Some(7), Some(7)],
  ]
  guard race_csv(reference, estimates) is Object(stats) &&
    stats["segments"] is Array(sections) &&
    stats["quartiles"] is Array(q) &&
    stats["orders"] is Array(orders) else {
    fail("missing comparison distribution")
  }
  assert_eq(stats["maximum"], @json.to_json(90))
  assert_eq(stats["peak_value"], @json.to_json(8))
  assert_eq(stats["peak"], @json.to_json(3))
  assert_eq(stats["ranked"], @json.to_json([1, 2, 0]))
  let gap : Double = @json.from_json(stats["gap"])
  assert_true((gap - ((184.0 / 6).sqrt() - 1)).abs() < 1.0e-12)
  assert_eq(q[0], @json.to_json([0.0, 2.5, 5, 7.5, 8]))
  assert_eq(q[1], @json.to_json([1, 1, 1, 1, 1]))
  let order : Array[Int32] = @json.from_json(orders[0])
  assert_eq(order[:4].to_owned(), [2, 4, 0, 6])
  assert_eq(orders[1], @json.null)
  assert_eq(sections.length(), 6)
  assert_true(sections[0] is { "first": 0, "count": 1, "peak": 0, .. })
  for i in [1, 2, 4] {
    assert_true(sections[i] is { "first": Null, "count": 0, "peak": Null, .. })
  }
  assert_true(
    sections[3] is { "start": 3, "unit": "m", "count": 2, "peak": 3, .. },
  )
  guard sections[5] is { "end": 6, "count": 3, "peak": 5, "rmse": rms, .. } else {
    fail("expected final sample in the last bin")
  }
  let scores : Array[Double] = @json.from_json(rms)
  assert_true((scores[0] - (104.0 / 3).sqrt()).abs() < 1.0e-12)
  assert_eq(stats["max_rmse"], @json.to_json(scores[0]))
}

///|
test "comparison reindexes a stationary subwindow and preserves tied input order" {
  let track : Array[Double?] = [Some(30), Some(5), Some(5), Some(9)]
  guard race_csv([0, 5, 5, 9], [track, track], window=["1", "3"])
    is {
      "segments": Array(sections),
      "peak": 0,
      "gap": 0,
      "ranked": [0, 1],
      "orders": [Null, Null],
      ..
    } else {
    fail("invalid window statistics")
  }
  assert_eq(sections.length(), 2)
  assert_true(sections[0] is { "unit": "frames", "first": 0, "peak": 0, .. })
  assert_true(
    sections[1] is { "start": 1, "end": 2, "first": 1, "peak": 1, .. },
  )
}

///|
test "disjoint tracks have no peak, quantile, improvement or segment score" {
  guard race_csv([0, 1], [[Some(1), None], [None, Some(2)]])
    is {
      "segments": Array(sections),
      "peak": -1,
      "gap": Null,
      "quartiles": [Null, Null],
      ..
    } else {
    fail("comparison invented observations")
  }
  for section in sections {
    assert_true(
      section
      is { "count": 0, "max": Null, "peak": Null, "rmse": [Null, Null], .. },
    )
  }
}

///|
test "segment RMSE remains finite when squaring direct residuals would overflow" {
  let large : Array[Double?] = Array::make(7, Some(1.0e200))
  let small : Array[Double?] = Array::make(7, Some(1.0e-200))
  guard race_csv(Array::make(7, 0.0), [large, small])
    is { "segments": Array(sections), "ranked": [1, 0], .. } &&
    sections[0] is { "count": 2, "rmse": scores, .. } else {
    fail("expected two stationary frames")
  }
  assert_eq(scores, @json.to_json([1.0e200, 1.0e-200]))
}

///|
test "distance bins include the endpoint even if length times bin count overflows" {
  let track : Array[Double?] = [Some(0), Some(1.0e308)]
  guard race_csv([0, 1.0e308], [track, track])
    is { "segments": Array(sections), .. } &&
    sections[1] is { "first": 1, "end": finish, "count": 1, .. } else {
    fail("incorrect final section")
  }
  assert_eq(finish, @json.to_json(1.0e308))
}
