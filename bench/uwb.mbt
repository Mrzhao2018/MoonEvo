// Offline UWB benchmark. Each robot has five unknowns at the window centre:
// x, y, vx, vy and yaw. Height is observed, roll and pitch are approximated as zero.

///|
#derive(FromJson)
priv struct Endpoint {
  robot : Int32
  // A surveyed anchor (robot = -1), or a body lever arm with measured height
  // already added to z at this particular ranging timestamp.
  offset : @e.V
}

///|
priv struct Link {
  a : Endpoint
  b : Endpoint
  dt : Double
  distance : Double
}

///|
fn Endpoint::point(p : Endpoint, state : Array[Double], dt : Double) -> @e.V {
  if p.robot < 0 {
    return p.offset
  }
  let i = 5 * p.robot
  let c = @math.cos(state[i + 4])
  let s = @math.sin(state[i + 4])
  @e.v(
    state[i] + dt * state[i + 2] + c * p.offset.x - s * p.offset.y,
    state[i + 1] + dt * state[i + 3] + s * p.offset.x + c * p.offset.y,
    p.offset.z,
  )
}

///|
// Signed partial derivatives of the tag-to-tag (or tag-to-anchor) distance.
fn Endpoint::jacobian(
  p : Endpoint,
  state : Array[Double],
  dt : Double,
  unit : @e.V,
  row : Array[Double],
) -> Unit {
  if p.robot < 0 {
    return
  }
  let i = 5 * p.robot
  let c = @math.cos(state[i + 4])
  let s = @math.sin(state[i + 4])
  row[i] = unit.x
  row[i + 1] = unit.y
  row[i + 2] = dt * unit.x
  row[i + 3] = dt * unit.y
  row[i + 4] = unit.y * (c * p.offset.x - s * p.offset.y) -
    unit.x * (s * p.offset.x + c * p.offset.y)
}

///|
priv struct NormalEquations {
  lower : Array[Array[Double]]
  rhs : Array[Double]
}

///|
fn NormalEquations::new(n : Int32) -> NormalEquations {
  {
    lower: Array::makei(n, i => Array::make(i + 1, 0.0)),
    rhs: Array::make(n, 0.0),
  }
}

///|
// Cholesky solve for the damped Gauss-Newton step. The matrix is 5x5 or 15x15.
fn NormalEquations::solve(
  sys : NormalEquations,
  damping : Double,
) -> Array[Double] raise {
  let a = sys.lower
  let x = sys.rhs
  let n = x.length()
  for i in 0..<n {
    a[i][i] += damping
    for j in 0..<=i {
      let mut v = a[i][j]
      for k in 0..<j {
        v -= a[i][k] * a[j][k]
      }
      if i == j {
        guard v > 0 && v.is_finite() else { fail("invalid UWB normal matrix") }
        a[i][j] = v.sqrt()
      } else {
        a[i][j] = v / a[j][j]
        x[i] -= a[i][j] * x[j]
      }
    }
    x[i] /= a[i][i]
  }
  for k in 0..<n {
    let i = n - 1 - k
    for j in (i + 1)..<n {
      x[i] -= a[j][i] * x[j]
    }
    x[i] /= a[i][i]
  }
  x
}

///|
fn range_loss(
  links : Array[Link],
  state : Array[Double],
  system? : NormalEquations,
) -> Double {
  let mut value = 0.0
  for link in links {
    let { a, b, dt, distance, } = link
    let delta = a.point(state, dt).sub(b.point(state, dt))
    let length = delta.norm()
    let error = length - distance
    // Smooth robust loss with a 10 cm transition, in a cancellation-safe form.
    let scale = (1.0 + error * error / 0.01).sqrt()
    value += error * error / (scale + 1.0)
    if system is Some(sys) && length > 1.0e-12 {
      let row = Array::make(state.length(), 0.0)
      a.jacobian(state, dt, delta.scale(1.0 / length), row)
      b.jacobian(state, dt, delta.scale(-1.0 / length), row)
      for i, ji in row {
        let weighted = ji / scale
        sys.rhs[i] -= weighted * error
        for j in 0..<=i {
          sys.lower[i][j] += weighted * row[j]
        }
      }
    }
  }
  value
}

///|
fn refine_ranges(
  links : Array[Link],
  seed : Array[Double],
) -> Array[Double] raise {
  let mut state = seed
  let mut damping = 1.0e-3
  for _ in 0..<80 {
    let sys = NormalEquations::new(state.length())
    let before = range_loss(links, state, system=sys)
    let step = sys.solve(damping)
    let candidate = Array::makei(state.length(), i => state[i] + step[i])
    let after = range_loss(links, candidate)
    guard before.is_finite() && after.is_finite() else {
      fail("nonfinite range fit")
    }
    if after <= before {
      state = candidate
      if before - after < 1.0e-12 {
        break
      }
      damping = (damping * 0.3).max(1.0e-9)
    } else {
      damping *= 10.0
      if damping > 1.0e10 {
        break
      }
    }
  }
  state
}

///|
// Subtract the mean squared-range equation to eliminate the common x²+y²
// term. Ignore velocity and horizontal lever arms only for this initial guess.
fn anchor_seed(links : Array[Link]) -> (Double, Double) raise {
  guard links.length() >= 5 else { fail("too few UWB anchor observations") }
  // A single instant leaves velocity unobserved. With only one tag the
  // rotated lever arm and the horizontal body position are interchangeable.
  let arm = links[0].a.offset
  guard links.iter().any(l => l.dt != links[0].dt) &&
    links.iter().any(l => l.a.offset.x != arm.x || l.a.offset.y != arm.y) else {
    fail("need multiple ranging times and body tags")
  }
  let equations = links.map(fn(link) {
    let p = link.b.offset
    let dz = p.z - link.a.offset.z
    @e.v(
      2 * p.x,
      2 * p.y,
      p.x * p.x + p.y * p.y + dz * dz - link.distance * link.distance,
    )
  })
  let mut sum = @e.v(0, 0, 0)
  for p in equations {
    sum = sum.add(p)
  }
  let mean = sum.scale(1.0 / equations.length().to_double())
  let mut xx = 0.0
  let mut xy = 0.0
  let mut yy = 0.0
  let mut xz = 0.0
  let mut yz = 0.0
  for p in equations {
    let q = p.sub(mean)
    xx += q.x * q.x
    xy += q.x * q.y
    yy += q.y * q.y
    xz += q.x * q.z
    yz += q.y * q.z
  }
  let det = xx * yy - xy * xy
  guard det > 1.0e-10 * (xx + yy) * (xx + yy) else {
    fail("degenerate UWB anchors")
  }
  ((yy * xz - xy * yz) / det, (xx * yz - xy * xz) / det)
}

///|
fn locate_window(links : Array[Link]) -> (Array[Double], Array[Double]) raise {
  let anchors = []
  for robot in 0..<3 {
    let own = []
    for link in links {
      if link.a.robot == robot && link.b.robot == -1 {
        own.push(Link::{ ..link, a: { ..link.a, robot: 0, }, })
      }
    }
    let (x, y) = anchor_seed(own)
    let mut best = []
    let mut loss = 1.0e100
    for k in 0..<4 {
      let seed = [x, y, 0.0, 0.0, k.to_double() * @math.PI / 2.0]
      let state = refine_ranges(own, seed)
      let cost = range_loss(own, state)
      if cost < loss {
        best = state
        loss = cost
      }
    }
    guard best.length() == 5 else { fail("no finite anchor solution") }
    anchors.append(best)
  }
  (anchors, refine_ranges(links, anchors))
}
