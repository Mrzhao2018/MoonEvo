///|
test "positive Sim3 handles planar tracks and scales only positions" {
  let points = [v(1, 2, 0), v(2, 2, 0), v(4, 6, 0), v(3, 8, 0)]
  let target = points.map(p => v(12 - 2.5 * p.y, 4 + 2.5 * p.x, -1))
  let fit = fit_similarity(points, target).unwrap()
  assert_true((fit.scale - 2.5).abs() < 1.0e-12)
  for i, p in points {
    assert_true(fit.apply(p).sub(target[i]).norm() < 1.0e-12)
  }
  let p = parse("1 1 2 0 0 0 0 1", "x", tum_id="a")["a"][0]
  let q = fit.pose(p)
  assert_true((det(q.rot.unwrap()) - 1.0).abs() < 1.0e-12)
  assert_true((rotation_error_deg(p, q).unwrap() - 90.0).abs() < 1.0e-10)
  assert_true((rotation_rpe_deg(p, q, q, p).unwrap() - 180.0).abs() < 1.0e-10)
  assert_true(rotation_rpe_deg(p, p, q, q).unwrap() < 1.0e-10)
  let no = { ..p, rot: None, }
  assert_true(fit.pose(no).rot is None)
  assert_true(rotation_error_deg(no, q) is None)
  assert_true(rotation_rpe_deg(p, q, no, q) is None)
  assert_true(fit_similarity(points, [p.p, p.p, p.p, p.p]) is None)
  assert_true(
    try {
      ignore(fit_similarity(points, [p.p]))
      false
    } catch {
      _ => true
    },
  )
}
