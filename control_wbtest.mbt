///|
test "downward step uses signed overshoot and a sustained two percent band" {
  let step = step_response(
    [1, 1, 1, 0, 0, 0, 0, 0],
    [1, 1, 1, 0.2, -0.25, 0.01, 0, 0],
    0.5,
  )
  assert_true(step is { "overshoot_pct": 25, "settling_s": 1, .. })
  assert_true(
    step_response([0, 0, 0, 1, 1, 1], [0, 0, 0, 0, 0, 1], 1.0)
    is { "settling_s": Null, .. },
  )
  assert_true(
    step_response([0, 0, 0, 1, 0, 1], [0, 0, 0, 0, 0, 1], 1.0) is Null,
  )
}

///|
test "interpolated spike with insufficient observed support is not a delay" {
  let x : Array[Double] = [0, 0, 0, 0, 1, 2, 3, 4, 5, 6, 7, 8, 8, 8, 8, 8]
  assert_true(
    motion_lag(x, x, 0.1, indices=[
      0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7,
    ])
    is Null,
  )
}

///|
test "constant speed and stationary signals have no identifiable motion lag" {
  let x : Array[Double] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
  assert_true(motion_lag(x, x, 0.1) is Null)
  assert_true(motion_lag(x.map(_ => 0.0), x, 0.1) is Null)
}
