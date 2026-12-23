///|
test "range can be perfect while relative translation is wrong" {
  let a : Pose = {
    t: 0L,
    p: v(0, 0, 0),
    rot: Some(eye()),
    source: "test",
    line: 1,
    normalized: false,
  }
  let b = { ..a, p: v(1, 0, 0), }
  let turn = [v(0, -1, 0), v(1, 0, 0), v(0, 0, 1)]
  let y = { ..b, p: v(0, 1, 0), rot: Some(turn), }
  let (e, r) = relative_errors(a, b, a, y)
  assert_true(distance_error(a.p, b.p, a.p, y.p) == 0)
  assert_true((e.unwrap() - 2.0.sqrt()).abs() < 1.0e-12)
  assert_true((r.unwrap() - 90).abs() < 1.0e-10)
  assert_true(relative_errors(b, a, y, a).0.unwrap() < 1.0e-12)
  assert_true(relative_errors(a, b, a, { ..y, rot: None, }) == (e, None))
  assert_true(relative_errors(a, b, { ..a, rot: None, }, y) == (None, None))
  let tf : Transform = { r: turn, t: v(3, 4, 5), rank: 3, count: 2, }
  assert_true(
    relative_errors(a, y, tf.pose(a), tf.pose(y)) == (Some(0.0), Some(0.0)),
  )
}

///|
test "quaternion signs and half turns" {
  let p = parse(
      "0 0 0 0 0 0 0 1\n1 0 0 0 0 0 0 -1\n2 0 0 0 1 0 0 0",
      "q",
      tum_id="A",
    )["A"]
  assert_true(relative_errors(p[0], p[0], p[0], p[1]).1 == Some(0.0))
  assert_true(
    (relative_errors(p[0], p[0], p[0], p[2]).1.unwrap() - 180).abs() < 1.0e-10,
  )
}

///|
test "pair output uses configured direction and spans" {
  let a = parse(pair(false), "ref")
  let b = parse(pair(true), "est")
  let cfg = { ..example("pair"), pairs: [["B", "A"]], }
  b["B"].remove(1) |> ignore
  let report = evaluate(cfg, a, b, trace("", ""), fn(_) { () })
  let metric = report.metrics["relative_position_m:B|A"]
  assert_true(metric.valid == 200 && metric.total == 201)
  assert_true((metric.rmse.unwrap() - 0.2).abs() < 1.0e-12)
  assert_true(report.metrics["relative_rotation_deg:B|A"].maximum == Some(0.0))
}

///|
test "rotation vector sign, tiny angles, half turns and unavailable orientation" {
  let a = parse(
      "0 0 0 0 0 0 0 1\n1 0 0 0 0 0 -1 1\n2 0 0 0 1 -2 3 0\n3 0 0 0 0 -1 0 1.0e-9\n4 0 0 0 1.0e-12 0 0 1",
      "test",
      tum_id="A",
    )["A"]
  for p in a {
    let w = rotation_vector_deg(a[0], p).unwrap()
    assert_true(
      (w.norm() - rotation_error_deg(a[0], p).unwrap()).abs() < 1.0e-10,
    )
  }
  assert_true(
    (rotation_vector_deg(a[0], a[1]).unwrap().z + 90.0).abs() < 1.0e-10,
  )
  assert_true(rotation_vector_deg(a[0], a[2]).unwrap().z > 140.0)
  assert_true(rotation_vector_deg(a[0], a[3]).unwrap().y < -179.99)
  assert_true(rotation_vector_deg(a[0], a[4]).unwrap().x > 1.0e-10)
  assert_true(rotation_vector_deg(a[0], { ..a[0], rot: None, }) is None)
}
