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
