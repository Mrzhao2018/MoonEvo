///|
test "fleet camera bridges partial references without altering the observations" {
  let frames = Array::makei(7, i => fleet_frame(i.to_int64()))
  for i, f in frames {
    f.pose(Some(@e.v(i.to_double(), 2, 0)), Some(@e.v(0, 0, 100)))
    // Only frames 1 and 5 have both references.
    if i == 1 || i == 5 {
      f.pose(Some(@e.v(i.to_double() + 4, 4, 0)), None)
    }
  }
  let c = fleet_centers(frames, 2)
  assert_eq(c.map(p => p.x), [3.0, 3, 4, 5, 6, 7, 7])
  assert_true(c.all(p => p.y == 3 && p.z == 0))
  assert_eq(frames[2].points.length(), 2)
  assert_eq(frames[2].references, 1)
}

///|
test "camera has a stable origin with no complete tick or with no observations" {
  let frames = [fleet_frame(0), fleet_frame(1), fleet_frame(2)]
  let empty = fleet_projection(frames, 3, 3)
  assert_true(empty is { "closest": -1, "camera": { "envelope": [], .. }, .. })
  frames[1].pose(None, Some(@e.v(-7, 8, 1)))
  frames[2].pose(Some(@e.v(2, 3, 4)), None)
  assert_true(fleet_centers(frames, 3).all(p => p == @e.v(-7, 8, 1)))
}

///|
test "camera hull preserves screen bounds at every pitch and both yaw extrema" {
  let cloud : Array[(Double, Double)] = []
  for i in 0..<83 {
    for j in 0..<19 {
      cloud.push((i.to_double() / 10, j.to_double() - 9))
    }
  }
  cloud.push((0.0, -9))
  cloud.push((0.0, 9))
  cloud.push((8.2, -9))
  cloud.push((8.2, 9))
  cloud.push((3.0, 11))
  cloud.push((7.0, -10))
  let hull = camera_hull(cloud.copy())
  assert_eq(hull.length(), 6)
  // Linear forms proportional to (±sin pitch, -cos pitch).
  for slope in -100..<101 {
    for z in [-1.0, 0.0, 1.0] {
      fn bounds(points : Array[(Double, Double)]) -> (Double, Double) {
        let mut lo = 1.0e9
        let mut hi = -1.0e9
        for p in points {
          let y = p.0 * slope.to_double() + p.1 * z
          lo = lo.min(y)
          hi = hi.max(y)
        }
        (lo, hi)
      }
      assert_true(bounds(cloud) == bounds(hull))
    }
  }
}

///|
test "camera hull degenerates to a point or endpoints for flat formations" {
  assert_eq(camera_hull([(1.0, 2), (1, 2), (1, 2)]), [(1.0, 2)])
  assert_eq(camera_hull([(2.0, 0), (1, 0), (1.4, 0), (1.5, 0)]), [
    (1.0, 0),
    (2, 0),
  ])
  assert_eq(camera_hull([(0.0, 2), (0, -3), (0, 1), (0, 2)]), [
    (0.0, -3),
    (0, 2),
  ])
}

///|
test "nearest pair skips invalid ticks, respects the configured order and permits zero spacing" {
  let reference =
    #|t_ns,robot_id,x,y,z
    #|0,A,0,0,0
    #|0,B,2,0,0
    #|0,C,3,0,0
    #|1,A,0,0,0
    #|1,B,2,0,0
    #|1,C,3,0,0
    #|2,A,0,0,0
    #|2,B,2,0,0
    #|2,C,3,0,0
  let estimate =
    #|t_ns,robot_id,x,y,z
    #|0,A,0,0,0
    #|0,C,0,0,0
    #|1,A,0,0,0
    #|1,B,1,0,0
    #|1,C,2,0,0
    #|2,A,3,4,0
    #|2,B,0,0,0
    #|2,C,0,0,0
  let config = {
    ..@e.example("pair"),
    alignment: "none",
    pairs: [["B", "A"], ["B", "C"]],
  }
  let request : Json = {
    "reference": reference,
    "estimate": estimate,
    "config": @json.to_json(config).stringify(),
  }
  guard run(request.stringify())
    is { "fleet": { "nearest": Array(rows), "closest": 2, "pairs": 2, .. }, .. } else {
    fail("unexpected fleet projection")
  }
  assert_true(rows[0] is { "d": Null, "valid": 0, .. })
  assert_true(rows[1] is { "d": 1, "valid": 2, "pair": "B ↔ A", .. })
  assert_true(rows[2] is { "d": 0, "valid": 2, "pair": "B ↔ C", .. })
}
