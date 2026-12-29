///|
priv struct AnchorGeometry {
  count : Int32
  first_dt_ns : Int64
  last_dt_ns : Int64
  xy_min : Double
}

///|
// Linearize each robot's anchor links at its independent solution. No peer
// measurements, residual-dependent weights, damping or reference poses enter.
fn anchor_geometry(
  robot : Int32,
  state : Array[Double],
  links : Array[Link],
  times : Array[Int64],
  first : Int32,
  tick : Int64,
) -> AnchorGeometry {
  let cols = Array::makei(5, _ => [])
  let row = Array::make(state.length(), 0.0)
  let base = 5 * robot
  let mut count = 0
  let mut first_dt_ns = 0L
  let mut last_dt_ns = 0L
  let mut defined = true
  for j, link in links {
    let { a, b, dt, .. } = link
    if a.robot != robot || b.robot != -1 {
      continue
    }
    // Use the exact source timestamps even for a range 1 ns from the tick.
    last_dt_ns = times[first + j] - tick
    if count == 0 {
      first_dt_ns = last_dt_ns
    }
    count += 1
    let delta = a.point(state, dt).sub(b.offset)
    let length = delta.norm()
    if !length.is_finite() || length <= 1.0e-12 {
      // An undefined derivative invalidates this score. Still count all links.
      defined = false
      continue
    }
    a.jacobian(state, dt, delta.scale(1.0 / length), row)
    // Eliminate nuisance directions before the two position columns.
    for k in 0..<5 {
      cols[k].push(row[base + (k + 2) % 5])
    }
  }
  {
    count,
    first_dt_ns,
    last_dt_ns,
    xy_min: if defined {
      projected_xy_min(cols)
    } else {
      0.0
    },
  }
}

///|
// In-place Householder QR on [vx, vy, yaw, x, y] in column-major order.
// After three reflectors, the trailing block is the component of the x,y
// columns orthogonal to the nuisance space. Two more reduce it to 2x2.
fn projected_xy_min(cols : Array[Array[Double]]) -> Double {
  let n = cols[0].length()
  guard n >= 5 else { return 0.0 }
  // MILUV units are metres, seconds and radians. Conservatively return zero
  // for numerical rank loss at a pivot or in the projected position block.
  let tol = 1.0e-12 * n.to_double().sqrt()
  for k in 0..<5 {
    let v = cols[k]
    let mut norm2 = 0.0
    for i in k..<n {
      norm2 += v[i] * v[i]
    }
    let norm = norm2.sqrt()
    guard norm.is_finite() && norm > tol else { return 0.0 }
    let diag = if v[k] >= 0 { -norm } else { norm }
    v[k] -= diag
    // H = I - 2vv'/||v||² with ||v||² = -2 * diag * v[k].
    for j in (k + 1)..<5 {
      let col = cols[j]
      let mut dot = 0.0
      for i in k..<n {
        dot += v[i] * col[i]
      }
      let scale = dot / (diag * v[k])
      for i in k..<n {
        col[i] += scale * v[i]
      }
    }
    v[k] = diag
  }
  // R = [[a, b], [0, d]]. Use |det R| / sigma_max to avoid subtraction
  // of nearly equal eigenvalues when the horizontal geometry is weak.
  let a = cols[3][3]
  let b = cols[4][3]
  let d = cols[4][4]
  let hi = ((a + d) * (a + d) + b * b).sqrt()
  let lo = ((a - d) * (a - d) + b * b).sqrt()
  let score = 2.0 * (a * d).abs() / (hi + lo)
  if score.is_finite() && score > tol {
    score
  } else {
    0.0
  }
}
