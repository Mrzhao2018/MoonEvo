///|
// One millisecond is exactly six decimal places in nanoseconds. Build an
// integer string before parsing so the extra negative tick is representable.
fn read_ms(text : String) -> Int64 raise {
  let invalid = Failure(
    "请用十进制毫秒，最多 6 位小数（1 ns）。",
  )
  let s = text.trim()
  let n = if s.has_prefix("+") || s.has_prefix("-") { s[1:] } else { s }
  let (whole, frac) = match n.split_once(".") {
    Some((w, f)) => {
      guard !f.is_empty() && f.length() <= 6 && f.all(Char::is_ascii_digit) else {
        raise invalid
      }
      (w, f)
    }
    None => (n, "")
  }
  guard !whole.is_empty() &&
    whole.length() <= 13 &&
    whole.all(Char::is_ascii_digit) else {
    raise invalid
  }
  let sign = if s.has_prefix("-") { "-" } else { "" }
  @string.parse_int64(sign + whole.to_owned() + frac.pad_end(6, '0'), radix=10) catch {
    _ => raise Failure("毫秒数超出 Int64 纳秒范围。")
  }
}

///|
fn show_ms(ns : Int64) -> String {
  // Only take magnitudes after division. abs(MIN_VALUE) overflows.
  let whole = (ns / 1000000L).abs().to_string()
  let rem = (ns % 1000000L).abs()
  let sign = if ns < 0L { "-" } else { "" }
  if rem == 0L {
    sign + whole
  } else {
    let digits = rem.to_string().pad_start(6, '0').trim_end(chars="0")
    "\{sign}\{whole}.\{digits}"
  }
}

///|
fn offset_grid(input : Json) -> Json raise {
  guard input is [String(start), String(stop), String(stride), String(limit)] else {
    raise Failure("缺少扫描参数。")
  }
  let lo = read_ms(start)
  let hi = read_ms(stop)
  let step = read_ms(stride)
  guard lo < hi &&
    lo <= 0L &&
    hi >= 0L &&
    step > 0L &&
    lo % step == 0L &&
    hi % step == 0L else {
    raise Failure(
      "区间须包含 0，起点小于终点，两端均为正步长的整数倍。",
    )
  }
  // Test the quotients separately first. hi - lo can exceed Int64, and
  // incrementing a final candidate at Int64.MAX_VALUE would wrap around.
  let first = lo / step
  let last = hi / step
  guard first >= -100L && last <= 100L && last - first <= 100L else {
    raise Failure("最多 101 个候选，请增大步长或缩小范围。")
  }
  let values = Array::makei((last - first).to_int() + 1, i => {
    ((first + i.to_int64()) * step).to_string()
  })
  let gap = if limit.trim().is_empty() {
    ""
  } else {
    let g = read_ms(limit)
    guard g > 0L else {
      raise Failure("请填写正的插值上限，或留空关闭插值。")
    }
    g.to_string()
  }
  { "offsets_ns": @json.to_json(values), "interpolate_ns": gap }
}

///|
#derive(FromJson)
priv struct OffsetContext {
  count : Int32
  estimates : Int32
  nominal : Bool
  evo : Bool
  same_frame : Bool
  tolerance : String
  span : String
  offset : String
  period : String
  gap : String
}

///|
fn offset_unsigned(s : String) -> Int64? {
  let digits = s.strip_prefix("+").unwrap_or(s[:])
  guard !digits.is_empty() && digits.all(Char::is_ascii_digit) else {
    return None
  }
  Some(@string.parse_int64(digits, radix=10)) catch {
    _ => None
  }
}

///|
fn offset_defaults(input : Json) -> Json raise {
  let c : OffsetContext = @json.from_json(input)
  if c.count == 0 || c.estimates == 0 {
    return { "reason": "该成员缺少一侧轨迹，请核对编号。" }
  }
  if c.nominal {
    return {
      "reason": "KITTI 仅有名义时间，无法分析时钟偏移。",
    }
  }
  if c.evo {
    return {
      "reason": "请在导入时切换到一对一配对，或使用有界插值。",
    }
  }
  guard offset_unsigned(c.tolerance) is Some(tol) &&
    offset_unsigned(c.span) is Some(span) else {
    return {
      "reason": "请将近邻容差和跨度上限设为非负整数纳秒。",
    }
  }
  let gap = if c.gap.is_empty() {
    ""
  } else {
    guard offset_unsigned(c.gap) is Some(g) && g > 0L else {
      return {
        "reason": "请将插值上限设为正整数纳秒，或留空关闭。",
      }
    }
    show_ms(g)
  }
  if !c.same_frame {
    return {
      "reason": "请先将两侧原始位置转换到相同坐标系。",
    }
  }
  // A period is an unsigned distance between signed timestamps. Even
  // when that distance cannot be used as an offset, smaller scans work.
  let period = @string.parse_uint64(c.period, radix=10) catch {
    _ => return { "reason": "采样周期无效。" }
  }
  guard period > 0UL else { return { "reason": "采样周期无效。" } }
  let step = if period > @int64.MAX_VALUE.reinterpret_as_uint64() {
    1000000L
  } else {
    period.reinterpret_as_int64()
  }
  let base = @string.parse_int64(c.offset, radix=10)
  let count = ((c.count - 1) / 3).clamp(min=1, max=6).to_int64()
  let radius = step * count.min(@int64.MAX_VALUE / step)
  {
    "min": show_ms(-radius),
    "max": show_ms(radius),
    "step": show_ms(step),
    "gap": gap,
    "current": show_ms(base),
    "tolerance": show_ms(tol),
    "span": show_ms(span),
  }
}

///|
#derive(FromJson)
priv struct ScanPoint {
  offset_ns : String
  common_rmse_m : Json
}

///|
#derive(FromJson)
priv struct ScanSummary {
  rows : Array[ScanPoint]
  common : Int32
  total : Int32
  base : String
  gap : String
  original : String
}

///|
// Never rank the per-candidate RMSEs: those supports can differ. Resolve
// near-ties relative to the global minimum, not a rolling best candidate.
fn offset_review(input : Json) -> Json raise {
  let scan : ScanSummary = @json.from_json(input)
  let base = @e.ns(scan.base)
  let mut baseline = -1
  let mut minimum = None
  let mut peak = 0.0
  let totals : Array[String] = []
  let labels : Array[String] = []
  let values : Array[Double] = []
  for i, row in scan.rows {
    let offset = @e.ns(row.offset_ns)
    if offset == 0L {
      baseline = i
    }
    labels.push(show_ms(offset))
    totals.push(@e.shift(base, offset).to_string())
    if scan.common > 0 {
      guard row.common_rmse_m is Number(v, ..) && v.is_finite() && v >= 0.0 else {
        raise Failure("缺少共同帧误差。")
      }
      minimum = Some(v.min(minimum.unwrap_or(v)))
      peak = peak.max(v)
      values.push(v)
    }
  }
  guard baseline >= 0 else { raise Failure("偏移扫描缺少零基准。") }
  let mut count = 0
  let mut winner = -1
  if minimum is Some(best) {
    let tolerance = best.max(1.0) * 1.0e-12
    for i, x in values {
      if x - best <= tolerance {
        count += 1
        winner = i
      }
    }
  }
  let unique = count == 1
  {
    "baseline": baseline,
    "best": if unique {
      @json.to_json(winner)
    } else {
      @json.null
    },
    "count": count,
    "peak": if peak > 0.0 {
      peak
    } else {
      1.0
    },
    "boundary": unique && (winner == 0 || winner == scan.rows.length() - 1),
    "sparse": scan.common > 0 &&
    (scan.common < 3 || scan.common * 2 < scan.total),
    "gapChanged": @e.ns(scan.gap) != @e.ns(scan.original),
    "labels": @json.to_json(labels),
    "totals": @json.to_json(totals),
  }
}
