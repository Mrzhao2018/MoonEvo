///|
test "travel accumulates through turns, drops invalid windows and restarts" {
  let pair = fn(x : Double) { Some((v(x, 0, 0), v(1, 2 * x, 0))) }
  let samples = [
    pair(0),
    pair(1),
    pair(0),
    None,
    pair(2),
    pair(3),
    pair(4),
    pair(4),
    pair(4),
  ]
  let times = Array::makei(samples.length(), i => i.to_int64())
  assert_true(
    travel_ratios(times, samples, 2) ==
    [None, None, Some(2.0), None, None, None, Some(2.0), Some(2.0), None],
  )
  times[6] = 50L
  times[7] = 51L
  times[8] = 52L
  assert_true(travel_ratios(times, samples, 2)[6] is None)
  assert_true(travel_ratios(times, samples, 2)[7] is None)
  assert_true(travel_ratios(times, samples, 10).iter().all(x => x is None))
  assert_true(
    (Some(travel_ratios(times, samples, 0)) catch { _ => None }) is None,
  )
}

///|
test "travel forgets large expired jumps including at the minimum distance" {
  let samples = [1.0e6, 0.0, 0.0005, 0.001, 0.0015].map(x => {
    Some((v(x, 0, 0), v(2 * x, 0, 0)))
  })
  let ratios = travel_ratios([0L, 1L, 2L, 3L, 4L], samples, 2)
  assert_eq(ratios[3], Some(2.0))
  assert_eq(ratios[4], Some(2.0))
}

///|
test "travel matches direct window sums across block boundaries" {
  let times = Array::makei(109, i => i.to_int64())
  let pairs = times.map(t => {
    let x = t.to_double()
    Some((v(x * x, 0, 0), v(x, 0, 0)))
  })
  for k in [1, 2, 3, 10, 20, 50, 100] {
    let ratios = travel_ratios(times, pairs, k)
    for i in k..<times.length() {
      assert_eq(ratios[i], Some(1.0 / (2 * i - k).to_double()))
    }
  }
}
