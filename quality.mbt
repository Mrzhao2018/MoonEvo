///|
/// Elapsed nanoseconds can exceed Int64.MAX_VALUE across the Unix epoch.
fn quality_span(first : Int64, last : Int64) -> UInt64 {
  last.reinterpret_as_uint64() - first.reinterpret_as_uint64()
}

///|
fn quality_axis(poses : Array[Pose]) -> (Json, (Int64, Int64)?) {
  let count = poses.length()
  let intervals : Array[UInt64] = Array(capacity=count)
  let mut monotonic = true
  for i in 1..<count {
    let a = poses[i - 1].t
    let b = poses[i].t
    if b <= a {
      monotonic = false
      break
    }
    intervals.push(quality_span(a, b))
  }
  let mut period = None
  let mut jitter = None
  let mut longest = None
  let mut gaps = None
  let n = intervals.length()
  if monotonic && n > 0 {
    intervals.sort()
    // Match control.mbt's lower median. Keep every comparison in integer ns.
    let typical = intervals[(n - 1) / 2]
    period = Some(typical)
    longest = Some(intervals[n - 1])
    let mut long_count = 0
    // dt > 3 * typical without overflowing the product. All dt are positive.
    while long_count < n &&
          (intervals[n - 1 - long_count] - 1UL) / 3UL >= typical {
      long_count += 1
    }
    gaps = Some(long_count)
    if n >= 2 {
      // The largest absolute deviation is at one end of the sorted array.
      // Drop floor(n/20) such extremes to get nearest-rank P95 without a
      // second sort. Neither end can cross the median in these steps.
      let mut lo = 0
      let mut hi = n - 1
      for _ in 0..<(n / 20) {
        if typical - intervals[lo] > intervals[hi] - typical {
          lo += 1
        } else {
          hi -= 1
        }
      }
      jitter = Some((typical - intervals[lo]).max(intervals[hi] - typical))
    }
  }
  let report : Json = {
    "count": count,
    "monotonic": monotonic,
    "first_ns": nullable(poses.get(0).map(p => p.t.to_string())),
    "last_ns": nullable(poses.last().map(p => p.t.to_string())),
    "period_ns": nullable(period.map(t => t.to_string())),
    "frequency_hz": nullable(period.map(t => 1.0e9 / t.to_double())),
    "jitter_p95_ns": nullable(jitter.map(t => t.to_string())),
    "max_gap_ns": nullable(longest.map(t => t.to_string())),
    "long_gaps": nullable(gaps),
  }
  let bounds = if count > 0 && monotonic {
    Some((poses[0].t, poses[count - 1].t))
  } else {
    None
  }
  (report, bounds)
}

///|
/// Describe each full input stream after configured time offsets and before
/// association, interpolation or windowing. Period is the lower median of
/// positive intervals. Jitter is the nearest-rank P95 absolute deviation
/// from that period. Long gaps exceed three periods. The overlap fraction
/// measures duration relative to reference span, independent of match rate.
pub fn trajectory_quality(
  cfg : Config,
  refs : Map[String, Array[Pose]],
  est : Map[String, Array[Pose]],
) -> Json {
  let ids = refs.keys().to_array()
  for id in est.keys() {
    if !refs.contains(id) {
      ids.push(id)
    }
  }
  ids.sort()
  let robots : Map[String, Json] = Map([])
  for id in ids {
    let (reference, r) = quality_axis(refs.get(id).unwrap_or_default())
    let (estimate, e) = quality_axis(est.get(id).unwrap_or_default())
    let mut overlap = None
    let mut fraction = None
    if (r, e) is (Some((r0, r1)), Some((e0, e1))) {
      let first = r0.max(e0)
      let last = r1.min(e1)
      let duration = if first < last { quality_span(first, last) } else { 0UL }
      overlap = Some(duration.to_string())
      if r1 > r0 {
        fraction = Some(duration.to_double() / quality_span(r0, r1).to_double())
      }
    }
    robots[id] = {
      "reference": reference,
      "estimate": estimate,
      "overlap_ns": nullable(overlap),
      "overlap_fraction": nullable(fraction),
    }
  }
  {
    "nominal_time": cfg.reference.iter().any(g => g.format == "kitti"),
    "robots": @json.to_json(robots),
  }
}
