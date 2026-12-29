///|
test "loop poses close after 24 seconds and retain local drift in Sim(3)" {
  let (reference, estimate) = loop_slam()
  let truth = reference["A"]
  let raw = estimate["A"]
  assert_eq(truth.length(), 481)
  assert_eq(raw.length(), truth.length())
  assert_true(truth[0].p.sub(truth[480].p).norm() < 1.0e-12)
  for i, pose in truth {
    assert_eq(pose.t, i.to_int64() * 50000000L)
    assert_eq(raw[i].t, pose.t)
    assert_eq(pose.line, i + 1)
    assert_eq(raw[i].line, pose.line)
    let rot = raw[i].rot.unwrap()
    for j in 0..<3 {
      assert_true((rot[j].norm() - 1.0).abs() < 1.0e-12)
      assert_true(rot[j].dot(rot[(j + 1) % 3]).abs() < 1.0e-12)
    }
    if i > 0 && (i <= 240 || i > 360) {
      let travel = pose.p.sub(truth[i - 1].p).norm()
      let observed = raw[i].p.sub(raw[i - 1].p).norm()
      assert_true((observed / travel - 1.25).abs() < 1.0e-12)
    }
  }
  assert_eq(loop_frame(240).bump, 0.0)
  assert_eq(loop_frame(300).bump, 1.0)
  assert_eq(loop_frame(360).bump, 0.0)
}

///|
test "SLAM studio request reproduces the original TUM position and rotation scores" {
  guard run("{\"demo\":\"slam\"}")
    is {
      "ids": ["A"],
      "summary": {
        "frames": 481,
        "config": { "alignment": "sim3", .. },
        "metrics": Object(metrics),
        ..
      },
      ..
    } else {
    fail("missing loop simulation")
  }
  for
    (key, expected) in [
      ("raw:A", 3.3463245547045193),
      ("sim3:A", 0.3231128174320709),
      ("rotation_deg:A", 25.58787490992558),
      ("sim3_rotation_deg:A", 3.682998472785809),
    ] {
    guard metrics[key] is { "rmse": Number(score, ..), "valid": 481, .. } else {
      fail("missing score: " + key)
    }
    assert_true((score - expected).abs() < 1.0e-11)
  }
}

///|
test "loop comparison retains true frame times and common support across the gap" {
  let (truth, estimates) = loop_comparison()
  let a = estimates[0].1
  let b = estimates[1].1
  assert_eq(a.length(), 481)
  assert_eq(b.length(), 436)
  assert_eq(b[277].t, truth[277].t)
  assert_eq(b[278].t, truth[323].t)
  assert_eq(b[278].line, 279)
  assert_true(
    a[300].p.sub(truth[300].p.scale(1.03)).sub(@e.v(0.42, -0.42, 0)).norm() <
    1.0e-12,
  )
  let selected =
    #|{"demo":"loop","alignment":"sim3","eval_ns":["12000000000","18000000001"]}
  guard run(selected)
    is {
      "race": {
        "times_ns": Array(times),
        "fit_times_ns": Array(fit),
        "metrics": {
          "ape_m": { "common_indices": Array(absolute), .. },
          "rpe_m": { "common_indices": Array(relative), .. },
          ..
        },
        ..
      },
      ..
    } else {
    fail("missing loop comparison")
  }
  assert_eq(fit.length(), 436)
  assert_eq(times.length(), 121)
  assert_eq(absolute.length(), 76)
  assert_eq(relative.length(), 74)
  assert_eq(absolute[38], @json.to_json(83))
  assert_eq(relative[37], @json.to_json(84))
}
