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
test "a shift longer than the reference motion is flagged" {
  let r : Array[Double] = []
  let x : Array[Double] = []
  let ids = []
  for i in 0..<60 {
    r.push(ease(i, 15, 22))
    x.push(ease(i, 24, 31))
    ids.push(i)
  }
  assert_true(
    motion_lag(r, x, 0.05, indices=ids)
    is { "long_shift": true, "support": 7, .. },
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

///|
test "a gap of exactly three periods keeps derivatives, one ns more splits them" {
  let ticks = [0L, 300000000L, 1200000000L, 1500000000L]
  for extra in [0L, 1L] {
    let frames : Array[Frame] = []
    for i, t in ticks {
      let p : Pose = {
        t,
        p: v(0, 0, 0),
        source: "r",
        line: i,
        normalized: false,
        rot: None,
      }
      let x = {
        ..p,
        t: if i >= 2 {
          t + extra
        } else {
          t
        },
        p: v(t.to_double() / 1.0e9, 0, 0),
      }
      frames.push({ t, y: sample_row(Some(p)), x: sample_row(Some(x)), })
    }
    let d = dynamics(frames, "A", 1L, ticks, true)
    if extra == 0L {
      assert_true(
        d
        is {
          "velocity_samples": 3,
          "acceleration_samples": 2,
          "sampling": { "segments": 1, .. },
          ..
        },
      )
    } else {
      assert_true(
        d
        is {
          "velocity_samples": 2,
          "acceleration_samples": 0,
          "sampling": { "segments": 2, .. },
          ..
        },
      )
    }
  }
}
