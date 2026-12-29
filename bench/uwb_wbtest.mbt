///|
test "range loss gradient includes the two moving tag arms" {
  let links = [
    Link::{
      a: { robot: 0, offset: @e.v(0.16, -0.1, 1.3), },
      b: { robot: 1, offset: @e.v(-0.2, 0.18, 1.6), },
      distance: 1.2,
      dt: -0.23,
    },
  ]
  let x = [0.1, 0.2, -0.8, 0.9, 0.2, 1.2, -0.9, 0.5, -0.4, 1.7]
  let sys = NormalEquations::new(x.length())
  ignore(range_loss(links, x, system=sys))
  for i in 0..<x.length() {
    let v = x[i]
    x[i] = v + 1.0e-6
    let upper = range_loss(links, x)
    x[i] = v - 1.0e-6
    let lower = range_loss(links, x)
    x[i] = v
    assert_true((sys.rhs[i] + (upper - lower) / 2.0e-6).abs() < 1.0e-8)
  }
}

///|
test "recover three moving bodies at ninety degrees from noiseless ranges" {
  let anchors = [@e.v(-3, -3, 2), @e.v(-3, 4, 1), @e.v(3, 4, 2), @e.v(3, -3, 1)]
  let links = []
  for j in 0..<24 {
    let dt = (j.to_double() - 11.5) * 0.04
    let arm = if j % 2 == 0 { 0.17 } else { -0.17 }
    let b = Endpoint::{ robot: -1, offset: anchors[j / 2 % 4], }
    let tags = []
    let points = []
    for i in 0..<3 {
      let r = i.to_double()
      let a = Endpoint::{ robot: i, offset: @e.v(arm, 0, 1.2 + 0.1 * r), }
      let p = @e.v(r - 1.0 + 0.3 * dt, 0.5 * r - 0.2 * dt + arm, a.offset.z)
      tags.push(a)
      points.push(p)
      links.push(Link::{ a, b, dt, distance: p.sub(b.offset).norm(), })
    }
    for i in 0..<3 {
      let k = (i + 1) % 3
      links.push(Link::{
        a: tags[i],
        b: tags[k],
        dt,
        distance: points[i].sub(points[k]).norm(),
      })
    }
  }
  let (individual, joint) = locate_window(links)
  for x in [individual, joint] {
    for i in 0..<3 {
      let r = i.to_double()
      for j, expected in [r - 1.0, 0.5 * r, 0.3, -0.2] {
        assert_true((x[5 * i + j] - expected).abs() < 1.0e-6)
      }
      assert_true(@math.cos(x[5 * i + 4]).abs() < 1.0e-6)
      assert_true(@math.sin(x[5 * i + 4]) > 0)
    }
  }
  // A biased anchor moves the individual solution. The peer links should
  // then have a measurable effect on the common objective.
  links[0] = { ..links[0], distance: links[0].distance + 0.5, }
  let (separate, together) = locate_window(links)
  assert_true(range_loss(links, together) < range_loss(links, separate))
}

///|
test "reject unsupported or degenerate anchor geometry" {
  fn rejected(links : Array[Link]) -> Bool {
    try {
      ignore(anchor_seed(links))
      false
    } catch {
      _ => true
    }
  }
  assert_true(rejected([]))
  let line = Array::makei(8, i => Link::{
    a: { robot: 0, offset: @e.v(0.1 * (i % 2).to_double(), 0, 1), },
    b: { robot: -1, offset: @e.v(i.to_double(), 0, 2), },
    dt: 0.05 * i.to_double(),
    distance: 2,
  })
  assert_true(rejected(line))
  line[0] = { ..line[0], b: { robot: -1, offset: @e.v(0, 1, 2), }, }
  let single_time = line.map(l => Link::{ ..l, dt: 0, })
  let single_tag = line.map(l => Link::{ ..l, a: line[0].a, })
  assert_true(rejected(single_time))
  assert_true(rejected(single_tag))
}
