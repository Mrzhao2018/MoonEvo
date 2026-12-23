///|
/// Trailing ratio of estimated to reference travel over matched intervals.
/// Ignore windows containing invalid pairs, long gaps or negligible motion.
pub fn travel_ratios(
  times : Array[Int64],
  pairs : Array[(V, V)?],
  intervals : Int32,
  min_distance_m~ : Double = 0.001,
) -> Array[Double?] raise {
  let n = times.length()
  guard n == pairs.length() &&
    intervals > 0 &&
    min_distance_m.is_finite() &&
    min_distance_m > 0.0 else {
    fail("bad travel window")
  }
  let out : Array[Double?] = Array::make(n, None)
  let periods = []
  for i in 1..<n {
    guard times[i] > times[i - 1] && gap(times[i], times[i - 1]) is Some(dt) else {
      fail("bad travel timestamps")
    }
    periods.push(dt)
  }
  if intervals >= n {
    return out
  }
  periods.sort()
  let limit = cadence_limit(periods[(n - 2) / 2])
  let distances = Array::make(n, (0.0, 0.0))
  let mut valid = 0
  let mut planned = 0.0
  let mut measured = 0.0
  for i in 1..<n {
    guard within(times[i - 1], times[i], limit) &&
      pairs[i - 1] is Some((a, b)) &&
      pairs[i] is Some((c, d)) else {
      valid = 0
      planned = 0.0
      measured = 0.0
      continue
    }
    let p = c.sub(a).norm()
    let q = d.sub(b).norm()
    guard p.is_finite() && q.is_finite() else { fail("nonfinite travel") }
    distances[i] = (p, q)
    if valid >= intervals {
      let (r, x) = distances[i - intervals]
      planned -= r
      measured -= x
    }
    valid += 1
    planned += p
    measured += q
    if valid >= intervals && planned >= min_distance_m {
      let ratio = measured.max(0.0) / planned
      if ratio.is_finite() {
        out[i] = Some(ratio)
      }
    }
  }
  out
}
