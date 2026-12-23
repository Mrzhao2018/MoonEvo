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

///|
test "evaluation uses one shared scale, reports rotation and preserves raw RPE" {
  let r = parse(
    "0 0 0 0 0 0 0 1\n1 2 0 0 0 0 0 1\n2 0 2 0 0 0 0 1",
    "r",
    tum_id="A",
  )
  let x = parse(
    "0 0 0 0 0 0 0 1\n1 1 0 0 0 0 0 1\n2 0 1 0 0 0 1 0",
    "x",
    tum_id="A",
  )
  let cfg = { ..example("pair"), alignment: "sim3", }
  let report = evaluate_stream(cfg, r, x, trace("", ""), rotation=true)
  assert_true(report.metrics["sim3:team"].rmse.unwrap() < 1.0e-12)
  assert_true(report.metrics["raw:team"].rmse.unwrap() > 0.8)
  assert_true(report.metrics["rpe:A"].rmse.unwrap() > 1.0)
  assert_eq(report.metrics["rpe_rotation_deg:A"].valid, 2)
  assert_eq(report.metrics["rotation_deg:A"].maximum.unwrap(), 180.0)
  assert_true(report.metrics["sim3_rotation_deg:A"].maximum.unwrap() > 179.99)
  assert_true(publications(report)["report.md"].contains("Sim(3)"))
}
