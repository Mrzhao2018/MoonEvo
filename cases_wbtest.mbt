///|
test "all five tetra windows and partial coverage" {
  let cfg = example("tetra")
  let result = evaluate(
    cfg,
    parse(tetra(false), "r"),
    parse(tetra(true), "e"),
    trace("", ""),
    fn(_) { () },
  )
  assert_demo("tetra", result)
  let plot = result.plots
  for i in 0..<400 {
    if i >= 340 && i < 360 {
      assert_true(plot["holdout:9"][i] is None)
      continue
    }
    let n = plot["holdout:9"][i].unwrap().1
    assert_true(
      (n - (if i >= 100 && i < 140 { 0.12 } else { 0.0 })).abs() < 1.0e-9,
    )
    if i >= 160 && i < 240 {
      assert_true((plot["raw:7"][i].unwrap().1 - 0.12).abs() < 1.0e-9)
    }
    if i >= 240 && i < 320 {
      assert_true(plot["actual_volume"][i].unwrap().1 < 1.0e-10)
      assert_true(plot["target_volume"][i].unwrap().1 > 0.5)
    }
  }
}

///|
test "single consistent rotation and translation, tiny scale and singular templates" {
  for scale in [1.0, 0.000001] {
    let p = [v(1, 2, 3), v(-1, 3, 0), v(4, -2, 3), v(0, 1, 4)].map(x => {
      x.scale(scale)
    })
    let q = p.map(x => v(-x.z + scale, x.x, x.y - 2 * scale).scale(-1))
    let a = fit(p, q).unwrap()
    for i in 0..<4 {
      assert_true(a.apply(p[i]).sub(q[i]).norm() < 1.0e-9)
    }
  }
  let p = [v(0, 0, 0), v(1, 0, 0), v(0, 1, 0), v(0, 0, 1.0e-9)]
  assert_true((Some(formation(p, p)) catch { _ => None }) is None)
  let still = Array::make(4, v(1, 1, 1))
  assert_true(fit(still, p) is None)
  assert_true((Some(formation(still, p)) catch { _ => None }) is None)
}

///|
test "gap blocks multi-step RPE, pose-less, clock correction and interval" {
  let data = "t_ns,robot_id,x,y,z,qx,qy,qz,qw\n1,A,0,0,0,0,0,0,1\n2,A,1,0,0,0,0,0,1\n3,A,1,1,0,0,0,0,1"
  let other = "t_ns,robot_id,x,y,z,qx,qy,qz,qw\n0,A,0,0,0,0,0,0,1\n2,A,1,1,0,0,0,0,1"
  let cfg = {
    ..example("pair"),
    alignment: "none",
    step: 2,
    eval_ns: ["1", "4"],
  }
  let s = evaluate(
    cfg,
    parse(data, "r"),
    parse(other, "x", offset=1L),
    trace("", ""),
    fn(_) { () },
  )
  assert_true(s.metrics["rpe:A"].valid == 0 && s.metrics["rpe:A"].total == 1)
  assert_true(s.metrics["raw:A"].valid == 2)
  let pos = parse("t_ns,robot_id,x,y,z\n1,A,0,0,0\n2,A,1,0,0\n3,A,1,1,0", "pos")
  let r = evaluate(cfg, pos, pos, trace("", ""), fn(_) { () })
  assert_true(r.metrics["rpe:A"].reason == Some("no_orientation"))
}

///|
test "distance invariants and team pooling" {
  let a = v(1, 0, 0)
  let b = v(0, 2, 0)
  let tf = fn(x : V) { v(4 + x.y, 2 - x.x, x.z) }
  assert_true(distance_error(tf(a), tf(b), a, b).abs() < 1.0e-12)
  assert_true(distance_error(a, b, b, a) == 0)
  assert_true(distance_error(a.scale(2), v(0, 0, 0), a, v(0, 0, 0)) == 1)
  let p = parse(
    "t_ns,robot_id,x,y,z\n1,A,0,0,0\n1,B,0,0,0\n2,A,0,0,0\n2,B,0,0,0", "p",
  )
  let q = parse("t_ns,robot_id,x,y,z\n1,B,3,0,0\n1,A,0,0,0\n2,A,0,0,0", "q")
  let s = evaluate(
    { ..example("pair"), alignment: "none", },
    p,
    q,
    trace("", ""),
    fn(_) { () },
  )
  assert_true(s.metrics["raw:team"].rmse == Some(3.0.sqrt()))
}
