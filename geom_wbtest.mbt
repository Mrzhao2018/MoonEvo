///|
test "pair CSV and rigid fits" {
  let a = parse(pair(true), "x")
  let b = parse(pair(false), "y")
  let x = a["A"].map(s => s.p)
  let y = b["A"].map(s => s.p)
  let solo = fit(x, y).unwrap()
  assert_true(solo.apply(x[33]).sub(y[33]).norm() < 1.0e-10)
  let all = fit(x + a["B"].map(s => s.p), y + b["B"].map(s => s.p)).unwrap()
  assert_true((all.apply(x[0]).sub(y[0]).norm() - 0.1).abs() < 1.0e-10)
  assert_true(
    (distance_error(x[0], a["B"][0].p, y[0], b["B"][0].p) - 0.2).abs() < 1.0e-10,
  )
}

///|
test "proper planar fit, line, reflection and flat formation" {
  let q = [v(0, 0, 0), v(1, 0, 0), v(0, 1, 0)]
  let p = q.map(t => v(1 - t.y, 2 + t.x, 3))
  let r = fit(q, p).unwrap()
  assert_true(r.apply(q[2]).sub(p[2]).norm() < 1.0e-10)
  assert_true(fit([q[0], q[1], q[0]], q) is None)
  q.push(v(0, 0, 1))
  p.push(p[0])
  assert_true(formation(q, p).rank == 2)
  let mirrored = q.map(t => v(-t.x, t.y, t.z))
  assert_true(det(fit(q, mirrored).unwrap().r) > 0.9999999)
}

///|
test "millimetre motion at large map coordinates stays collinear" {
  let points = []
  for i in 0..<10000 {
    points.push(v(500000.0 + i.to_double() * 1.0e-7, 4000000.1, 0))
  }
  assert_true(fit(points, points) is None)
}

///|
test "a small planar square still constrains rotation in a projected map" {
  let o = v(500000, 4000000.1, 20)
  let q = [v(0, 0, 0), v(0.001, 0, 0), v(0, 0.001, 0), v(0.001, 0.001, 0)]
  let x = q.map(p => p.add(o))
  let y = q.map(p => v(-p.y, p.x, 0).add(o))
  let tf = fit(x, y).unwrap()
  assert_eq(tf.rank, 2)
  for i, p in x {
    assert_true(tf.apply(p).sub(y[i]).norm() < 2.0e-9)
  }
}

///|
test "an oblique line has no unique rigid or similarity fit" {
  let line = [v(0, 0, 0), v(1, 3, 3), v(2, 6, 6)]
  assert_true(fit(line, line) is None)
  assert_true(fit_similarity(line, line) is None)
}

///|
test "a tilted square has an exact rank-two fit" {
  let x = [v(0, 0, 0), v(9, 0, 0), v(0, 9, 0), v(9, 9, 0)]
  let y = [v(0, 0, 0), v(-7, 4, 4), v(4, -1, 8), v(-3, 3, 12)]
  for scale in [1.0, 1.0e-100, 1.0e100] {
    let tf = fit(x.map(p => p.scale(scale)), y.map(p => p.scale(scale))).unwrap()
    assert_eq(tf.rank, 2)
    for i, p in x {
      assert_true(
        tf.apply(p.scale(scale)).sub(y[i].scale(scale)).norm() < 1.0e-12 * scale,
      )
    }
  }
}

///|
test "four leaders collapsing to a square retain their affine predictions" {
  let origin = v(0, 0, 0)
  let q = [origin] + eye()
  let p = [origin, v(0, 1, 0), v(1, 0, 0), v(1, 1, 0)]
  let shape = formation(q, p)
  assert_eq(shape.rank, 2)
  assert_true(shape.condition is None)
  assert_true(shape.predict(v(0.25, 0.25, 0.25)) == v(0.5, 0.5, 0))
  // A small real out-of-plane component is above the relative rank cutoff.
  p[3] = v(1, 1, 1.0e-8)
  assert_eq(formation(q, p).rank, 3)
}

///|
test "extreme template units preserve the physical affine scale" {
  let q = [v(0, 0, 0)] + eye()
  for scale in [1.0e-180, 1.0e180] {
    let template = q.map(p => p.scale(scale))
    let shape = formation(template, template.map(p => p.scale(2)))
    assert_eq(shape.rank, 3)
    assert_eq(shape.sigma, [2.0, 2.0, 2.0])
    assert_eq(shape.volume, 8.0)
  }
}
