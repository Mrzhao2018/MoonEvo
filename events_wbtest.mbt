///|
test "threshold equality, gaps, absence and open intervals" {
  let events = detect_events(
    [0L, 10L, 20L, 30L, 40L, 50L, 60L, 200L],
    [
      Some(0.1),
      Some(0.2),
      Some(0.2),
      Some(0.1),
      None,
      None,
      Some(0.3),
      Some(0.4),
    ],
    "R",
    threshold_m=0.1,
  )
  assert_eq(events.length(), 4)
  assert_true(
    events[0] is { "peak": 1, "end": "recovered", "return_ns": "30", .. },
  )
  assert_true(events[1] is { "peak_m": Null, "end": "observed", .. })
  assert_true(events[2] is { "end": "gap", .. })
  assert_true(events[3] is { "end": "open", .. })
}

///|
test "missing sample does not certify recovery" {
  let e = detect_events([1L, 2L], [Some(0.2), None], "A", threshold_m=0.1)
  assert_true(e[0] is { "end": "unavailable", "return_ns": Null, .. })
}
