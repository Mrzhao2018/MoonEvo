// The display grid includes unsupported and height-contaminated instants.
// Only the paired, scored subset may index MoonBit's two trajectory reports.

///|
priv struct FlightReview {
  rows : Array[Array[Double?]]
  position : Array[Array[Array[Double]]]
  separation : Array[Array[Array[Double]]]
}

///|
fn decode_flight(data : Json) -> FlightReview raise {
  guard data is { "rows": Array(raw), "position": pos, "separation": sep, .. } &&
    raw.length() <= 30000 else {
    fail("invalid flight review")
  }
  let rows = raw.map(fn(entry) raise {
    guard entry is Array(values) && values.length() == 10 else {
      fail("invalid flight observation")
    }
    values.map(fn(x) raise {
      match x {
        Number(v, ..) if v.is_finite() => Some(v)
        Null => None
        _ => fail("expected finite number or null")
      }
    })
  })
  { rows, position: @json.from_json(pos), separation: @json.from_json(sep), }
}

///|
fn observation(row : Array[Double?], time : Double, id : Int32) -> Int32 raise {
  guard row.length() == 10 &&
    row[0] == Some(time) &&
    row[1] == Some(id.to_double()) &&
    row[2] is Some(count) &&
    count >= 0 &&
    count == count.to_int().to_double() &&
    row[6] is Some(peak) &&
    peak.is_finite() &&
    row[7] is Some(bits) &&
    bits >= 0 &&
    bits <= 127 &&
    bits == bits.to_int().to_double() else {
    fail("MILUV 观测行格式或时序错误")
  }
  let flags = bits.to_int()
  let one_sided = if count == 0 {
    guard row[3] is None && row[4] is None else {
      fail("missing anchor bounds")
    }
    false
  } else {
    guard row[3] is Some(first) &&
      row[4] is Some(last) &&
      first >= -500 &&
      last < 500 &&
      first <= last else {
      fail("invalid anchor window")
    }
    first >= 0 || last <= 0
  }
  let weak = match row[5] {
    Some(x) if x.is_finite() && x >= 0 && (flags & 1) == 0 => x < 0.2
    None if (flags & 1) != 0 => false
    _ => fail("invalid geometry")
  }
  guard (count >= 5 || (flags & 64) != 0) &&
    ((flags & 2) != 0) == one_sided &&
    ((flags & 4) != 0) == weak &&
    ((flags & 8) != 0) == (peak >= 3) &&
    (flags & 33) != 33 else {
    fail("MILUV 观测预警与输入不一致")
  }
  for k in 8..<10 {
    match row[k] {
      None if (flags & 33) != 0 => ()
      Some(v) if v.is_finite() && v >= 0 && (flags & 33) == 0 => ()
      _ => fail("invalid position error")
    }
  }
  flags
}

///|
fn flight_metric(
  series : Array[Array[Array[Double]]],
  frames : Array[Int32],
) -> Json raise {
  let n = frames.length()
  guard series.length() == 2 && series.iter().all(s => s.length() == n) else {
    fail("MILUV 配对误差数量不一致")
  }
  if n == 0 {
    return @json.null
  }
  let mut wins = 0
  let sums = [0.0, 0.0]
  let best = [0, 0, 0]
  let worst = [0, 0, 0]
  let change = fn(i : Int32, j : Int32) { series[1][i][j] - series[0][i][j] }
  for i in 0..<n {
    let energy = [0.0, 0.0]
    for m in 0..<2 {
      let row = series[m][i]
      guard row.length() == 3 else { fail("expected three errors") }
      for x in row {
        guard x >= 0 && x.is_finite() else { fail("invalid flight error") }
        energy[m] += x * x
      }
      sums[m] += energy[m]
    }
    if energy[1] < energy[0] {
      wins += 1
    }
    for j in 0..<3 {
      if change(i, j) < change(best[j], j) {
        best[j] = i
      }
      if change(i, j) > change(worst[j], j) {
        worst[j] = i
      }
    }
  }
  let rmse = sums.map(s => (s / (3 * n).to_double()).sqrt())
  let gain = if rmse[0] > 0 {
    @json.to_json(100.0 * (1.0 - rmse[1] / rmse[0]))
  } else {
    @json.null
  }
  {
    "wins": @json.to_json(wins),
    "rmse": @json.to_json(rmse),
    "gain": gain,
    "best": @json.to_json(best.map(i => frames[i])),
    "worst": @json.to_json(worst.map(i => frames[i])),
  }
}

///|
fn flight_review(input : FlightReview) -> Json raise {
  let rows = input.rows
  guard rows.length() > 0 &&
    rows.length() <= 30000 &&
    rows.length() % 3 == 0 &&
    rows[0].length() == 10 &&
    rows[0][0] is Some(start) &&
    start >= 0 &&
    start < 100000 else {
    fail("invalid flight length")
  }
  let base = (start * 10).to_int()
  let axis = []
  let frames = []
  // Gaps use inclusive indices on the full 10 Hz grid. A different
  // exclusion reason within a gap does not mean tracking has resumed.
  let gaps : Array[Json] = []
  let mut gap_start = 0
  let mut gap_flags = 0
  fn close_gap(stop : Int32) -> Unit {
    if gap_flags != 0 {
      gaps.push({ "start": gap_start, "end": stop - 1, "flags": gap_flags })
      gap_flags = 0
    }
  }
  // Per member. One-sided, weak, high, retrospective regression, excluded.
  let events : Array[Array[Array[Int32]]] = Array::makei(3, _ => {
    Array::makei(5, _ => [])
  })
  let triggered = [0, 0, 0]
  let hit = [0, 0, 0]
  let improved = [0, 0, 0]
  let fallback = [0.0, 0.0, 0.0]
  let cooperative = [0.0, 0.0, 0.0]
  for i in 0..<(rows.length() / 3) {
    let mut common = -1
    let mut team = 0
    for j in 0..<3 {
      let f = observation(rows[3 * i + j], (base + i).to_double() / 10, j + 1)
      if j == 0 {
        common = f & 49
      }
      guard common == (f & 49) else { fail("inconsistent flight mask") }
      if (f & 64) != 0 {
        team = team | 1
      }
      if (f & 8) != 0 {
        team = team | 16
      }
      for k, bit in [2, 4, 8] {
        if (f & bit) != 0 {
          events[j][k].push(i)
        }
      }
      if common != 0 {
        events[j][4].push(i)
      }
    }
    guard team == (common & 17) else { fail("incorrect team support") }
    axis.push(if common == 0 { frames.length() } else { -1 })
    if common == 0 {
      close_gap(i)
      frames.push(i)
    } else {
      if gap_flags == 0 {
        gap_start = i
      }
      gap_flags = gap_flags | common
    }
  }
  close_gap(axis.length())
  let pos = flight_metric(input.position, frames)
  let sep = flight_metric(input.separation, frames)
  for k, i in frames {
    for j in 0..<3 {
      let row = rows[3 * i + j]
      let a = input.position[0][k][j]
      let b = input.position[1][k][j]
      for m, x in [a, b] {
        guard row[8 + m] is Some(v) && (x - v).abs() <= 1.0e-9 * (1.0 + v) else {
          fail("MILUV 诊断与复算误差不一致")
        }
      }
      let warn = (row[7].unwrap().to_int() & 6) != 0
      if b - a >= 0.10 {
        events[j][3].push(i)
        if warn {
          hit[j] += 1
        }
      }
      if warn {
        triggered[j] += 1
        if b < a {
          improved[j] += 1
        }
      }
      cooperative[j] += b * b
      fallback[j] += if warn { a * a } else { b * b }
    }
  }
  let rms = fn(values : Array[Double]) {
    if frames.is_empty() {
      @json.null
    } else {
      @json.to_json(values.map(x => (x / frames.length().to_double()).sqrt()))
    }
  }
  {
    "axis": @json.to_json(axis),
    "gaps": Json::array(gaps),
    "position": pos,
    "separation": sep,
    "events": @json.to_json(events),
    "triggered": @json.to_json(triggered),
    "hit": @json.to_json(hit),
    "improved": @json.to_json(improved),
    "cooperative": rms(cooperative),
    "fallback": rms(fallback),
  }
}
