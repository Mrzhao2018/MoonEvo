///|
fn[T : ToJson] nullable(x : T?) -> Json {
  match x {
    Some(v) => @json.to_json(v)
    None => @json.null
  }
}

///|
fn Stats::json(s : Stats) -> Json {
  {
    "total": s.total,
    "valid": s.valid,
    "mean": nullable(s.mean),
    "rmse": nullable(s.rmse),
    "median": nullable(s.median),
    "p95": nullable(s.p95),
    "maximum": nullable(s.maximum),
    "reason": nullable(s.reason),
  }
}

///|
pub(all) struct Stats {
  valid : Int32
  total : Int32
  mean : Double?
  rmse : Double?
  median : Double?
  p95 : Double?
  maximum : Double?
  reason : String?
}

///|
pub fn stats(
  values : Array[Double],
  total : Int32,
  reason~ : String = "no_valid_samples",
) -> Stats {
  let n = values.length()
  if n == 0 {
    return {
      valid: 0,
      total,
      mean: None,
      rmse: None,
      median: None,
      p95: None,
      maximum: None,
      reason: Some(reason),
    }
  }
  let a = values.copy()
  a.sort()
  // Neumaier compensation preserves small signed components across cancellation.
  // Rescale before squaring if the sums could overflow or become subnormal.
  let largest = if a[0].abs() > a[n - 1].abs() {
    a[0].abs()
  } else {
    a[n - 1].abs()
  }
  let scale = if largest > 1.0e145 || (largest > 0 && largest < 1.0e-145) {
    largest
  } else {
    1.0
  }
  let mean_scale = if largest > 1.0e298 { largest } else { 1.0 }
  let mut sum = 0.0
  let mut correction = 0.0
  let mut sq = 0.0
  for value in a {
    let x = value / mean_scale
    let next = sum + x
    correction += if sum.abs() >= x.abs() {
      sum - next + x
    } else {
      x - next + sum
    }
    sum = next
    let y = value / scale
    sq += y * y
  }
  let quant = fn(p : Double) {
    let s = (n - 1).to_double() * p
    let i = s.to_int()
    if i == n - 1 {
      a[i]
    } else {
      let w = s - i.to_double()
      let delta = a[i + 1] - a[i]
      if delta.is_finite() {
        a[i] + w * delta
      } else {
        (1 - w) * a[i] + w * a[i + 1]
      }
    }
  }
  {
    valid: n,
    total,
    mean: Some((sum + correction) / n.to_double() * mean_scale),
    rmse: Some((sq / n.to_double()).sqrt() * scale),
    median: Some(quant(0.5)),
    p95: Some(quant(0.95)),
    maximum: Some(a[n - 1]),
    reason: None,
  }
}

// Nonnegative difference with overflow represented by None.

///|
fn gap(a : Int64, b : Int64) -> Int64? {
  let d = if a >= b { a - b } else { b - a }
  if d < 0L {
    None
  } else {
    Some(d)
  }
}

///|
pub(all) struct Sync {
  poses : Array[Pose?]
  diagnostics : Json
}

///|
pub fn associate(
  axis : Array[Int64],
  stream : Array[Pose],
  tol : Int64,
) -> Sync raise {
  if tol < 0L {
    fail("negative tolerance")
  }
  let dropped : Array[Json] = []
  let drop = fn(i : Int32, label : String) {
    let p = stream[i]
    dropped.push({ "line": p.line, "source": p.source, "reason": label })
  }
  let poses = []
  let errors = []
  let mut next = 0
  let mut skipped = 0
  let mut nearer = 0
  let mut norm = 0
  for i, p in stream {
    if i > 0 && stream[i - 1].t >= p.t {
      fail("bad stream order")
    }
    if p.normalized {
      norm += 1
    }
  }
  for i, t in axis {
    if i > 0 && axis[i - 1] >= t {
      fail("bad axis order")
    }
    while next < stream.length() &&
          stream[next].t < t &&
          !(gap(stream[next].t, t) is Some(d) && d <= tol) {
      drop(next, "expired")
      next += 1
      skipped += 1
    }
    while next + 1 < stream.length() && stream[next].t < t {
      let a = gap(stream[next].t, t)
      let b = gap(stream[next + 1].t, t)
      if (a, b) is (Some(x), Some(y)) && y < x {
        drop(next, "superseded")
        next += 1
        nearer += 1
      } else {
        break
      }
    }
    if next < stream.length() && gap(stream[next].t, t) is Some(d) && d <= tol {
      poses.push(Some(stream[next]))
      errors.push(d.to_double())
      next += 1
    } else {
      poses.push(None)
    }
  }
  for i in next..<stream.length() {
    drop(i, "remaining")
  }
  let diagnostics : Json = {
    "dropped": @json.to_json(dropped),
    "absolute_dt_ns": stats(errors, axis.length()).json(),
    "input": stream.length(),
    "matched": errors.length(),
    "match_rate": if axis.is_empty() {
      0.0
    } else {
      errors.length().to_double() / axis.length().to_double()
    },
    "expired": skipped,
    "superseded": nearer,
    "remaining": stream.length() - next,
    "unmatched_axis": axis.length() - errors.length(),
    "normalized": norm,
  }
  { poses, diagnostics, }
}

///|
pub fn within(lo : Int64, hi : Int64, limit : Int64) -> Bool {
  gap(lo, hi) is Some(d) && d <= limit
}

///|
#derive(ToJson, FromJson)
pub(all) struct Input {
  path : String
  format : String
  id : String
  offset_ns : String
  frame : String
  clock : String
  source : String
}

///|
#derive(ToJson, FromJson)
pub(all) struct Config {
  reference : Array[Input]
  estimate : Array[Input]
  anchor : String
  tolerance_ns : String
  max_span_ns : String
  alignment : String
  step : Int32
  fit_ns : Array[String]
  eval_ns : Array[String]
  leaders : Array[String]
  template : Map[String, V]
  pairs : Array[Array[String]]
  max_condition : Double
  trace : String
  checks : String
}

///|
pub fn decode(text : String) -> Config raise {
  let j = @json.parse(document_text(text), reject_duplicate_keys=true)
  let c : Config = @json.from_json(j)
  validate_config(c)
  c
}

///|
/// Also check directly constructed Config values at the evaluation boundary.
fn validate_config(c : Config) -> Unit raise {
  if ns(c.tolerance_ns) < 0L || ns(c.max_span_ns) < 0L {
    fail("negative timing bounds")
  }
  ignore(interval(c.fit_ns))
  ignore(interval(c.eval_ns))
  if (c.trace == "") != (c.checks == "") {
    fail("trace and checks must be provided together")
  }
  if c.step < 1 ||
    c.max_condition < 1.0 ||
    !c.max_condition.is_finite() ||
    !["all", "shared", "individual", "none", "sim3"].contains(c.alignment) {
    fail("bad step/condition/alignment")
  }
  for group in [c.reference, c.estimate] {
    if group.is_empty() {
      fail("missing input")
    }
    for g in group {
      ignore(ns(g.offset_ns))
      if g.path.has_prefix("/") ||
        g.path.has_prefix("\\") ||
        g.path.contains(":") {
        fail("relative input paths required")
      }
      if g.path == "" ||
        g.frame == "" ||
        g.clock == "" ||
        g.source == "" ||
        g.frame != group[0].frame ||
        g.clock != group[0].clock {
        fail("declare a common frame and clock per side")
      }
      validate_format(g)
    }
  }
  let kitti = c.reference[0].format == "kitti"
  for group in [c.reference, c.estimate] {
    if group.iter().any(g => (g.format == "kitti") != kitti) {
      fail("KITTI requires frame-indexed inputs on both sides")
    }
  }
  if c.reference[0].clock != c.estimate[0].clock {
    fail("declare common corrected clock")
  }
}

///|
fn validate_format(g : Input) -> Unit raise {
  if g.format == "csv" {
    return
  }
  if !["tum", "kitti", "euroc"].contains(g.format) ||
    g.id == "" ||
    ["team", "leaders", "followers"].contains(g.id) ||
    g.id.iter().any(c => c < ' ') ||
    g.id.contains_any(chars=",\r\n\"|:") {
    fail("expected csv or tum/kitti/euroc with valid id")
  }
}

///|
pub fn ns(s : String) -> Int64 raise {
  @string.parse_int64(s, radix=10)
}

///|
pub fn interval(a : Array[String]) -> (Int64, Int64)? raise {
  if a.is_empty() {
    return None
  }
  if a.length() != 2 || ns(a[0]) >= ns(a[1]) {
    fail("invalid half-open interval")
  }
  Some((ns(a[0]), ns(a[1])))
}

///|
fn inside(t : Int64, w : (Int64, Int64)?) -> Bool {
  match w {
    None => true
    Some((a, b)) => t >= a && t < b
  }
}
