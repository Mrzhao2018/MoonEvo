///|
test "anchor timing uses integer timestamps and excludes peers and other robots" {
  let state = Array::make(15, 0.0)
  let tick = 1000000000000000000L
  let times = [tick - 700000000L] // one range precedes the selected window
  let links = []
  let foreign = Link::{
    a: { robot: 0, offset: @e.v(0, 0, 1), },
    b: { robot: -1, offset: @e.v(0, 1, 1), },
    dt: -0.5,
    distance: 1,
  }
  times.push(tick - 500000000L)
  links.push(foreign)
  // Balanced rays along each axis, with symmetric arms and times. All five
  // columns are orthogonal and the two position columns each have norm 2.
  for dt in [-200000000L, 200000000L] {
    for arm in [-0.1, 0.1] {
      let p = @e.v(arm, 0, 1)
      for ray in [@e.v(1, 0, 0), @e.v(0, 1, 0)] {
        times.push(tick + dt)
        links.push(Link::{
          a: { robot: 1, offset: p, },
          b: { robot: -1, offset: p.add(ray), },
          dt: dt.to_double() / 1.0e9,
          distance: 1,
        })
      }
    }
  }
  times.push(tick + 299999998L)
  links.push(Link::{
    a: links[1].a,
    b: foreign.a,
    dt: 0.299999998,
    distance: 0.1,
  })
  let g = anchor_geometry(1, state, links, times, 1, tick)
  assert_true(g.count == 8)
  assert_true(g.first_dt_ns == -200000000L && g.last_dt_ns == 200000000L)
  assert_true((g.xy_min - 2.0).abs() < 1.0e-12)
  // Moving the tick to 1 ns before the first anchor range weakens the
  // position constraint without changing the spatial arrangement.
  let later = links.map(l => Link::{ ..l, dt: l.dt + 0.200000001, })
  let h = anchor_geometry(1, state, later, times, 1, tick - 200000001L)
  assert_true(h.first_dt_ns == 1L && h.last_dt_ns == 400000001L)
  assert_true(h.xy_min > 1.4 && h.xy_min < 1.42)
  links[1] = { ..links[1], b: { robot: -1, offset: links[1].a.offset, }, }
  let zero = anchor_geometry(1, state, links, times, 1, tick)
  assert_true(zero.count == 8 && zero.xy_min == 0)
}

///|
test "projected position sensitivity preserves a small singular value" {
  // The large components parallel to vx, vy and yaw must vanish. The
  // remaining 2x2 block [[1,1],[0,eps]] has sigma_min near eps/sqrt(2).
  fn check(eps : Double, yaw : Double) -> Double {
    projected_xy_min([
      [1, 0, 0, 0, 0],
      [0, 1, 0, 0, 0],
      [0, 0, yaw, 0, 0],
      [2, 3, 4, 1, 0],
      [4, 2, 5, 1, eps],
    ])
  }
  assert_true((check(1.0e-8, 1) - 1.0e-8 / 2.0.sqrt()).abs() < 1.0e-20)
  assert_true(check(0, 1) == 0)
  assert_true(check(1, 0) == 0)
  assert_true(check(1.0e-13, 1) == 0)
  assert_true(projected_xy_min(Array::makei(5, _ => [1, 0, 0, 0])) == 0)
}
