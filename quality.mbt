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
  quality_report(cfg, refs, est, Map([]))
}

///|
fn quality_report(
  cfg : Config,
  refs : Map[String, Array[Pose]],
  est : Map[String, Array[Pose]],
  evaluated : Map[String, Array[Json]],
) -> Json {
  let nominal = cfg.reference.iter().any(g => g.format == "kitti")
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
    let advice = []
    axis_advice(advice, "参考", reference)
    axis_advice(advice, "估计", estimate)
    let mut overlap = None
    let mut fraction = None
    if (r, e) is (Some((r0, r1)), Some((e0, e1))) {
      let first = r0.max(e0)
      let last = r1.min(e1)
      let duration = if first < last { quality_span(first, last) } else { 0UL }
      if first > last {
        advice.push(
          quality_note(
            "input", "no_overlap", "两侧时间范围没有交集。", "核对时间单位、采集起点与已配置的时钟偏移。",
          ),
        )
      } else if first == last {
        advice.push(
          quality_note(
            "input", "point_overlap", "两侧时间范围仅在一个时刻相交。",
            "检查采集起止时间和样本数量，再判断可比较的区间。",
          ),
        )
      } else if r0 != e0 || r1 != e1 {
        advice.push(
          quality_note(
            "input",
            "partial_overlap",
            "两侧起止时间不同，共同覆盖 \{advice_duration(duration.to_string())}。",
            "比较误差时核对评估窗口及实际配对覆盖率。",
            level="info",
          ),
        )
      }
      overlap = Some(duration.to_string())
      if r1 > r0 {
        fraction = Some(duration.to_double() / quality_span(r0, r1).to_double())
      }
    }
    if nominal {
      advice.push(
        quality_note(
          "input",
          "nominal_time",
          "KITTI 使用帧号生成的名义 10 Hz 时间轴。",
          "判断实际采样抖动时请查阅原始时间戳。",
          level="info",
        ),
      )
    }
    if cfg.reference.get(0) is Some(a) &&
      cfg.estimate.get(0) is Some(b) &&
      a.frame != b.frame {
      advice.push(
        quality_note(
          "input", "frame_mismatch", "两侧坐标系不同。", "先核对坐标系变换，再解释原始位置误差。",
        ),
      )
    }
    if evaluated.get(id) is Some(notes) {
      advice.append(notes)
    }
    let warnings = advice.filter(n => n is { "level": "warning", .. })
    let info = advice.filter(n => n is { "level": "info", .. })
    robots[id] = {
      "advice": @json.to_json(warnings + info),
      "reference": reference,
      "estimate": estimate,
      "overlap_ns": nullable(overlap),
      "overlap_fraction": nullable(fraction),
    }
  }
  { "nominal_time": nominal, "robots": @json.to_json(robots) }
}
