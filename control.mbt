///|
/// Estimate the sample lag of the strongest signed reference motion.
/// Search the same reference window for every offset. Reject weak, tied
/// and boundary optima, where the lag cannot be identified reliably.
fn motion_lag(
  r : Array[Double],
  x : Array[Double],
  dt : Double,
  indices? : Array[Int32],
) -> Json {
  let n = r.length()
  if n < 9 || dt > 1.0 {
    return @json.null
  }
  let mut peak = 1
  let mut hi = 0.0
  let mut lo = 0.0
  for i in 1..<n {
    let d = r[i] - r[i - 1]
    if d.abs() > hi.abs() + 1.0e-10 {
      hi = d
      peak = i
    }
    if i == 1 || d.abs() < lo {
      lo = d.abs()
    }
  }
  if hi.abs() < 1.0e-8 || hi.abs() - lo < 1.0e-9 {
    return @json.null
  }
  let active = fn(i : Int32) { (r[i] - r[i - 1]) / hi > 0.01 }
  let mut a = peak
  let mut b = peak
  while a > 1 && active(a - 1) {
    a -= 1
  }
  while b < n - 1 && active(b + 1) {
    b += 1
  }
  // A few interpolated increments can match a noise spike at an arbitrary lag.
  // Count distinct reference intervals, not synthetic grid samples.
  let mut support = 0
  if indices is Some(ids) {
    for j in a..<(b + 1) {
      if ids[j] != ids[j - 1] {
        support += 1
      }
    }
    if support < 6 {
      return @json.null
    }
  }
  let mut radius = 0
  while radius < 64 &&
        (radius + 1).to_double() * dt <= 2.000000001 &&
        a > radius + 1 &&
        b + radius + 1 < n {
    radius += 1
  }
  if radius < 2 {
    return @json.null
  }
  let mut best = 1.0e300
  let mut second = 1.0e300
  let mut lag = 0
  for k in -radius..<(radius + 1) {
    let mut cost = 0.0
    let mut energy = 0.0
    for j in a..<(b + 1) {
      let d = (r[j] - r[j - 1]) / hi
      let residual = (x[j + k] - x[j + k - 1]) / hi - d
      cost += residual * residual
      energy += d * d
    }
    let ratio = cost / energy
    if ratio < best {
      second = best
      best = ratio
      lag = k
    } else if ratio < second {
      second = ratio
    }
  }
  if best > 0.25 || second - best < 1.0e-8 || lag == radius || lag == -radius {
    return @json.null
  }
  {
    "seconds": lag.to_double() * dt,
    "long_shift": lag.abs() > b - a + 1,
    "from": if indices is Some(ids) {
      ids[a - 1]
    } else {
      a - 1
    },
    "to": if indices is Some(ids) {
      ids[b]
    } else {
      b
    },
    "normalized_mse": best,
    "support": if indices is None {
      b - a + 1
    } else {
      support
    },
  }
}

///|
/// A single ideal step, with at least three observations on either side.
fn step_response(r : Array[Double], x : Array[Double], dt : Double) -> Json {
  let n = r.length()
  if n < 6 {
    return @json.null
  }
  let target = r[n - 1]
  let change = target - r[0]
  if change.abs() < 1.0e-8 {
    return @json.null
  }
  let mut start = 0
  while start < n && (r[start] - r[0]).abs() < 1.0e-10 {
    start += 1
  }
  if start < 3 || start > n - 3 {
    return @json.null
  }
  let mut excess = 0.0
  let mut settled = start
  for i in start..<n {
    if (r[i] - target).abs() > 1.0e-10 {
      return @json.null
    }
    let diff = (x[i] - target) / change
    if diff > excess {
      excess = diff
    }
    if diff.abs() > 0.02 + 1.0e-12 {
      settled = i + 1
    }
  }
  {
    "start": start,
    "overshoot_pct": 100.0 * excess,
    "settling_s": if settled <= n - 3 {
      @json.to_json((settled - start).to_double() * dt)
    } else {
      @json.null
    },
  }
}

///|
fn dynamics(
  frames : Array[Frame],
  id : String,
  span : Int64,
  ticks : Array[Int64],
  same_frame : Bool,
) -> Json {
  let n = ticks.length()
  let mut velocity : V? = None
  let mut previous : V? = None
  let mut previous_dt = 0.0
  let speeds = []
  let accels = []
  let periods = []
  for i in 1..<n {
    periods.push(ticks[i] - ticks[i - 1])
  }
  periods.sort()
  let period = if n >= 2 { periods[(n - 2) / 2] } else { 0L }
  let cadence = period.to_double() / 1.0e9
  let limit = cadence_limit(period)
  for i, f in frames {
    let delta = if same_frame && complete(f, [id], span) {
      Some(f.x[id].p.sub(f.y[id].p))
    } else {
      None
    }
    let dt = if i > 0 {
      (ticks[i] - ticks[i - 1]).to_double() / 1.0e9
    } else {
      0.0
    }

    if delta is Some(d) &&
      previous is Some(p) &&
      dt > 0 &&
      motion_continuous(frames[i - 1], f, id, limit) {
      let speed = d.sub(p).scale(1.0 / dt)
      speeds.push(speed.norm())
      if velocity is Some(v) {
        accels.push(speed.sub(v).scale(2.0 / (dt + previous_dt)).norm())
      }
      velocity = Some(speed)
    } else {
      velocity = None
    }
    previous_dt = dt
    previous = delta
  }
  let axes : Map[String, Json] = Map([])
  let window = motion_window(frames, id, span, period, same_frame)
  if window.planned.length() >= 2 {
    for axis in ["x", "y", "z"] {
      let read = fn(p : V) {
        if axis == "x" {
          p.x
        } else if axis == "y" {
          p.y
        } else {
          p.z
        }
      }
      let r = window.planned.map(read)
      let x = window.est.map(read)
      axes[axis] = {
        "lag": motion_lag(r, x, cadence, indices=window.indices),
        "step": if window.exact {
          step_response(r, x, cadence)
        } else {
          @json.null
        },
      }
    }
  }
  {
    "velocity_rmse_m_s": nullable_score(stats(speeds, speeds.length()).rmse),
    "acceleration_rmse_m_s2": nullable_score(
      stats(accels, accels.length()).rmse,
    ),
    "velocity_samples": speeds.length(),
    "acceleration_samples": accels.length(),
    "axes": @json.to_json(axes),
    "sampling": window.info,
  }
}
