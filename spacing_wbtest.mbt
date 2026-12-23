///|
test "closest pair handles ties, collisions and missing robots" {
  let p = v(0, 0, 0)
  assert_true(closest_pair({ "a": p }) is None)
  let n = closest_pair({ "c": p, "b": p, "a": p }).unwrap()
  assert_true(n.a == "a" && n.b == "b" && n.distance == 0 && n.valid == 3)
  let q = closest_pair({ "a": p, "b": v(3, 0, 4) }).unwrap()
  assert_true(q.distance == 5 && q.valid == 1)
}
