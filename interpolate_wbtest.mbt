///|
test "bounded interpolation preserves nanoseconds, exact samples and gaps" {
  let s = parse("0 0 0 0 0 0 0 1\n0.000000004 4 8 0 0 0 1 0", "a", tum_id="x")["x"]
  let a = interpolate([-1L, 0L, 1L, 2L, 4L, 5L], s, 4L).poses
  assert_true(a[0] is None && a[5] is None)
  assert_true(a[1].unwrap().line == 1 && a[4].unwrap().line == 2)
  assert_true(a[2].unwrap().p == v(1, 2, 0))
  let mid = a[3].unwrap()
  assert_true(mid.t == 2L && mid.source == "a#1~a")
  assert_true(mv(mid.rot.unwrap(), v(1, 0, 0)).sub(v(0, 1, 0)).norm() < 1.0e-12)
  assert_true(interpolate([2L], s, 3L).poses[0] is None)
  assert_true(
    interpolate([2L], [s[0], { ..s[1], rot: None, }], 4L).poses[0].unwrap().rot
    is None,
  )
  assert_true((Some(interpolate([2L], s, 0L)) catch { _ => None }) is None)
}

///|
test "shortest arc across signed yaw boundary and timestamp overflow" {
  let s = parse("0 0 0 0 0 0 1 0.01\n1 0 0 0 0 0 -1 0.01", "a", tum_id="x")["x"]
  let r = slerp(s[0].rot.unwrap(), s[1].rot.unwrap(), 0.5)
  assert_true((angle_deg(r) - 180).abs() < 1.0e-10)
  let p = [{ ..s[0], t: @int64.MIN_VALUE, }, { ..s[1], t: @int64.MAX_VALUE, }]
  assert_true(interpolate([0L], p, @int64.MAX_VALUE).poses[0] is None)
}
