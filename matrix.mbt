// Matrices are arrays of three rows. SVD operates on columns.

///|
fn eye() -> Array[V] {
  [v(1, 0, 0), v(0, 1, 0), v(0, 0, 1)]
}

///|
fn transpose(a : Array[V]) -> Array[V] {
  [
    v(a[0].x, a[1].x, a[2].x),
    v(a[0].y, a[1].y, a[2].y),
    v(a[0].z, a[1].z, a[2].z),
  ]
}

///|
// Multiply by the transpose without allocating three temporary rows per pose.
fn inverse_rotate(a : Array[V], p : V) -> V {
  a[0].scale(p.x).add(a[1].scale(p.y)).add(a[2].scale(p.z))
}

///|
pub fn mv(a : Array[V], p : V) -> V {
  v(a[0].dot(p), a[1].dot(p), a[2].dot(p))
}

///|
fn mul(a : Array[V], b : Array[V]) -> Array[V] {
  let bt = transpose(b)
  a.map(p => mv(bt, p))
}

///|
pub fn det(a : Array[V]) -> Double {
  a[0].dot(a[1].cross(a[2]))
}

///|
fn rotate(a : Array[V], i : Int32, j : Int32, c : Double, s : Double) -> Unit {
  let x = a[i]
  let y = a[j]
  a[i] = x.scale(c).sub(y.scale(s))
  a[j] = x.scale(s).add(y.scale(c))
}

///|
priv struct Svd {
  u : Array[V]
  vt : Array[V]
  sigma : Array[Double]
  rank : Int32
}
// One-sided Jacobi rotations avoid squaring the matrix condition number.
// u stores unit columns transposed, vt stores the right basis in rows.

///|
fn svd(a : Array[V]) -> Svd raise {
  let b = transpose(a)
  let vt = eye()
  // Keep the column dot products in range, including for covariance matrices
  // whose entries already have squared position units.
  let mut largest = 0.0
  for p in b {
    largest = largest.max(p.x.abs()).max(p.y.abs()).max(p.z.abs())
  }
  let scale = if largest > 1.0e120 || (largest > 0.0 && largest < 1.0e-120) {
    largest
  } else {
    1.0
  }
  if scale != 1.0 {
    for i, p in b {
      b[i] = v(p.x / scale, p.y / scale, p.z / scale)
    }
  }
  // A null column can retain roundoff parallel to a nonzero column. Its
  // relative correlation never vanishes, even when the rotation rounds to
  // zero. Stop rotating at machine precision, well below the 1e-10 rank test.
  let tiny = 1.0e-15 * (largest / scale)
  let tiny_sq = tiny * tiny
  for sweep in 0..<48 {
    let mut changed = false
    for (i, j) in [(0, 1), (0, 2), (1, 2)] {
      let g = b[i].dot(b[j])
      let x = b[i].dot(b[i])
      let y = b[j].dot(b[j])
      if x <= tiny_sq ||
        y <= tiny_sq ||
        g.abs() <= 1.0e-15 * x.sqrt() * y.sqrt() {
        continue
      }
      let tau = (y - x) / (2.0 * g)
      let t = (if tau < 0.0 { -1.0 } else { 1.0 }) /
        (tau.abs() + (1.0 + tau * tau).sqrt())
      let c = 1.0 / (1.0 + t * t).sqrt()
      rotate(b, i, j, c, t * c)
      rotate(vt, i, j, c, t * c)
      changed = true
    }
    if !changed {
      break
    }
    if sweep == 47 {
      fail("Jacobi did not converge")
    }
  }
  for (i, j) in [(0, 1), (1, 2), (0, 1)] {
    if b[i].norm() < b[j].norm() {
      b.swap(i, j)
      vt.swap(i, j)
    }
  }
  let sigma = b.map(p => p.norm())
  let cutoff = sigma[0] * 1.0e-10
  let mut rank = 0
  for i in 0..<3 {
    if sigma[i] > cutoff {
      rank += 1
      b[i] = b[i].scale(1.0 / sigma[i])
    }
    sigma[i] *= scale
    if !sigma[i].is_finite() {
      fail("nonfinite decomposition")
    }
  }
  { u: b, vt, sigma, rank, }
}

///|
#derive(ToJson)
pub(all) struct Transform {
  r : Array[V]
  t : V
  count : Int32
  rank : Int32
}

///|
pub fn Transform::apply(self : Transform, p : V) -> V {
  mv(self.r, p).add(self.t)
}

///|
// Keep the centroid relative to a real point until after the fit. Adding
// the large world origin back before forming H can create a spurious axis.
fn center_offset(points : Array[V]) -> V {
  let mut sum = v(0, 0, 0)
  let mut correction = v(0, 0, 0)
  for p in points {
    let value = p.sub(points[0]).sub(correction)
    let next = sum.add(value)
    correction = next.sub(sum).sub(value)
    sum = next
  }
  sum.scale(1.0 / points.length().to_double())
}

///|
pub fn fit(x : Array[V], y : Array[V]) -> Transform? raise {
  if x.length() != y.length() {
    fail("unequal inputs")
  }
  if x.length() < 3 {
    return None
  }
  let a = center_offset(x)
  let b = center_offset(y)
  let h = Array::make(3, v(0, 0, 0))
  for i, p in x {
    let d = p.sub(x[0]).sub(a)
    let e = y[i].sub(y[0]).sub(b)
    h[0] = h[0].add(e.scale(d.x))
    h[1] = h[1].add(e.scale(d.y))
    h[2] = h[2].add(e.scale(d.z))
  }
  let s = svd(h)
  if s.rank < 2 {
    return None
  }
  // Complete both orthonormal bases right-handed, including rank two.
  s.u[2] = s.u[0].cross(s.u[1])
  s.vt[2] = s.vt[0].cross(s.vt[1])
  let r = mul(transpose(s.vt), s.u)
  let gram = mul(r, transpose(r))
  if (det(r) - 1.0).abs() > 1.0e-8 ||
    [0, 1, 2].iter().any(i => gram[i].sub(eye()[i]).norm() > 1.0e-8) {
    fail("invalid rotation")
  }
  let t = y[0].sub(mv(r, x[0])).add(b.sub(mv(r, a)))
  Some({ r, t, count: x.length(), rank: s.rank, })
}

///|
pub fn rpe(a : Pose, b : Pose, c : Pose, d : Pose) -> Double? {
  // The final inverse reference rotation preserves the norm.
  match (a.rot, b.rot, c.rot, d.rot) {
    (Some(r), Some(_), Some(s), Some(_)) =>
      Some(
        inverse_rotate(r, b.p.sub(a.p))
        .sub(inverse_rotate(s, d.p.sub(c.p)))
        .norm(),
      )
    _ => None
  }
}

///|
fn edges(p : Array[V]) -> Array[V] {
  transpose([p[1].sub(p[0]), p[2].sub(p[0]), p[3].sub(p[0])])
}

///|
#derive(ToJson)
pub(all) struct Shape {
  a : Array[V]
  b : V
  sigma : Array[Double]
  determinant : Double
  volume : Double
  rank : Int32
  condition : Double?
}

///|
pub fn Shape::predict(self : Shape, q : V) -> V {
  mv(self.a, q).add(self.b)
}

///|
pub fn formation(
  q : Array[V],
  p : Array[V],
  max_condition~ : Double = 1.0e8,
) -> Shape raise {
  if q.length() != 4 || p.length() != 4 {
    fail("four leaders required")
  }
  let s = svd(edges(q))
  if s.rank != 3 || s.sigma[0] / s.sigma[2] > max_condition {
    fail("singular or ill-conditioned template")
  }
  // Solve A Q = P in the two orthonormal bases.
  let pv = mul(edges(p), transpose(s.vt))
  let a = mul(
    pv.map(row => v(row.x / s.sigma[0], row.y / s.sigma[1], row.z / s.sigma[2])),
    s.u,
  )
  let diag = svd(a)
  let determinant = det(a)
  {
    a,
    b: p[0].sub(mv(a, q[0])),
    sigma: diag.sigma,
    determinant,
    volume: determinant.abs(),
    rank: diag.rank,
    condition: if diag.rank == 3 {
      Some(diag.sigma[0] / diag.sigma[2])
    } else {
      None
    },
  }
}
