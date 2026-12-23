// Black-box test, using only the package's public API.

///|
test "shared transform removes a global change of frame" {
  let source = @moonevo.parse(@moonevo.pair(false), "reference.csv")
  let moved = Map([])
  let rotation = [
    @moonevo.v(0, -1, 0),
    @moonevo.v(1, 0, 0),
    @moonevo.v(0, 0, 1),
  ]
  let tf = @moonevo.Transform::{
    r: rotation,
    t: @moonevo.v(3, -4, 2),
    count: 0,
    rank: 3,
  }
  for k, v in source {
    moved[k] = v.map(p => tf.pose(p))
  }
  let r = @moonevo.evaluate(
    @moonevo.example("pair"),
    source,
    moved,
    @moonevo.trace("", ""),
    fn(_) { () },
  )
  for k in ["shared:team", "rpe:A", "distance_abs:A|B"] {
    assert_true(r.metrics[k].rmse.unwrap() < 1.0e-8)
  }
}
