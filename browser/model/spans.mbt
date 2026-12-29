///|
// Build this once per comparison. A pooled team score has no peak of its
// own. Look up its members in experiment order, never in display sort order.
fn span_catalog(keys : Array[String], members : Array[String]) -> Json raise {
  let targets : Map[String, Map[String, Array[String]]] = Map([])
  for key in keys {
    guard key.split_once(":") is Some((kind, id)) else {
      raise Failure("片段指标格式无效。")
    }
    if id == "team" && members.length() <= 1 {
      continue
    }
    let mode = kind.to_owned()
    if !targets.contains(mode) {
      targets[mode] = Map([])
    }
    targets[mode][id.to_owned()] = if id == "team" {
      members.map(robot => mode + ":" + robot)
    } else {
      [key]
    }
  }
  @json.to_json(targets)
}

///|
fn span_number(x : Double?) -> Json {
  match x {
    Some(v) => @json.to_json(v)
    None => @json.null
  }
}

///|
// Peak times can differ by just one nanosecond at Unix epoch scale. If both
// the magnitude and time tie, keep the first candidate in experiment order.
fn span_peak(
  keys : Array[String],
  peaks : Array[Json],
  lo : Int64,
  hi : Int64,
) -> Json raise {
  guard keys.length() == peaks.length() else {
    raise Failure("片段峰值与分析对象不匹配。")
  }
  let mut best = -1.0
  let mut first = hi
  let mut result = @json.null
  for i, candidate in peaks {
    if candidate is Null {
      continue
    }
    guard candidate is { "abs": Number(x, ..), "first_ns": String(ns), .. } else {
      raise Failure("片段峰值格式无效。")
    }
    let t = @string.parse_int64(ns, radix=10)
    guard lo <= t && t <= hi && x >= 0 && x.is_finite() else {
      raise Failure("片段峰值超出有效范围。")
    }
    if x > best || (x == best && t < first) {
      best = x
      first = t
      result = { "key": keys[i], "abs": best, "first_ns": ns }
    }
  }
  result
}

///|
fn span_score(stats : Json, statistic : String) -> (Double?, Double?) raise {
  if stats is Null {
    return (None, None)
  }
  guard stats is Object(s) &&
    s.get("valid") is Some(Number(valid, ..)) &&
    s.get("total") is Some(Number(total, ..)) &&
    valid >= 0 &&
    valid <= total else {
    raise Failure("片段样本数无效。")
  }
  let score = match s.get(statistic) {
    Some(Number(x, ..)) if valid > 0 && x.is_finite() => Some(x)
    Some(Null) if valid == 0 => None
    _ => raise Failure("片段统计量无效。")
  }
  (score, if total > 0 { Some(valid / total) } else { None })
}

///|
// Only the selected metric and the peaks needed to navigate it cross the
// bridge. The original segment reports stay untouched for the JSON export.
fn model_spans(input : Json) -> Json raise {
  if input is { "catalog": keys, "members": members, .. } {
    return span_catalog(@json.from_json(keys), @json.from_json(members))
  }
  guard input
    is {
      "baseline": base,
      "statistic": String(statistic),
      "keys": keys,
      "segments": Array(segments),
      ..
    } &&
    segments.length() >= 2 &&
    segments.length() <= 6 &&
    ["rmse", "p95", "maximum"].contains(statistic) else {
    raise Failure("片段对比参数无效。")
  }
  let baseline : Int32 = @json.from_json(base)
  guard baseline >= 0 && baseline < segments.length() else {
    raise Failure("基准片段无效。")
  }
  let keys : Array[String] = @json.from_json(keys)
  let ranges = []
  let mut overlap = false
  let mut maximum = 0.0
  let mut missing = false
  let entries = segments.map(fn(segment) raise {
    guard segment
      is {
        "segment_ns": [String(start), String(end)],
        "stats": stats,
        "peaks": Array(peaks),
        ..
      } else {
      raise Failure("片段数据无效。")
    }
    let lo = @string.parse_int64(start, radix=10)
    let hi = @string.parse_int64(end, radix=10)
    guard lo <= hi else {
      raise Failure("片段结束时间早于开始时间。")
    }
    // Both ends are included, so adjacent selections sharing a frame overlap.
    for (a, b) in ranges {
      if a <= hi && lo <= b {
        overlap = true
      }
    }
    ranges.push((lo, hi))
    let (score, coverage) = span_score(stats, statistic)
    if score is Some(x) {
      maximum = maximum.max(x)
    } else {
      missing = true
    }
    let peak = span_peak(keys, peaks, lo, hi)
    (score, coverage, peak)
  })
  let reference = entries[baseline].0
  let rows : Array[Json] = entries.map(entry => {
    let (score, coverage, peak) = entry
    let delta = match (score, reference) {
      (Some(x), Some(y)) => Some(x - y)
      _ => None
    }
    {
      "value": span_number(score),
      "delta": span_number(delta),
      "coverage": span_number(coverage),
      "peak": peak,
    }
  })
  {
    "rows": rows,
    "maximum": maximum,
    "overlap": overlap,
    "missing": missing,
    "missing_base": reference is None,
  }
}
