///|
/// Shortest-arc SLERP in matrix form: A exp(w log(A^T B)).
fn slerp(a : Array[V], b : Array[V], w : Double) -> Array[V] {
  let r = mul(transpose(a), b)
  let skew = v(r[2].y - r[1].z, r[0].z - r[2].x, r[1].x - r[0].y)
  let c = (r[0].x + r[1].y + r[2].z - 1.0) * 0.5
  let n = skew.norm()
  if c >= 0 && n < 1.0e-15 {
    return a
  }
  let axis = if c < -0.99 {
    // Near pi the antisymmetric part vanishes. Take the longest
    // column of (R + R^T)/2 - cos(theta) I, then orient it.
    let rt = transpose(r)
    let basis = eye()
    let mut u = v(0, 0, 0)
    for i in 0..<3 {
      let h = r[i].add(rt[i]).scale(0.5).sub(basis[i].scale(c))
      if h.norm() > u.norm() {
        u = h
      }
    }
    u.scale((if u.dot(skew) < 0 { -1.0 } else { 1.0 }) / u.norm())
  } else {
    skew.scale(1.0 / n)
  }
  let theta = w * @math.atan2(n, 2 * c)
  let cos = @math.cos(theta)
  let sin = @math.sin(theta)
  let columns = eye().map(e => {
    e
    .scale(cos)
    .add(axis.cross(e).scale(sin))
    .add(axis.scale((1 - cos) * axis.dot(e)))
  })
  mul(a, transpose(columns))
}

///|
/// Keep exact samples; bracketed samples can reuse endpoints.
pub fn interpolate(
  axis : Array[Int64],
  stream : Array[Pose],
  max_gap : Int64,
) -> Sync raise {
  if max_gap <= 0L {
    fail("interpolation requires positive max gap")
  }
  for i, p in stream {
    if i > 0 && stream[i - 1].t >= p.t {
      fail("bad stream order")
    }
  }
  let poses : Array[Pose?] = []
  let audit : Array[Json] = []
  let mut j = 0
  let mut exact = 0
  let mut generated = 0
  for i, t in axis {
    if i > 0 && axis[i - 1] >= t {
      fail("bad axis order")
    }
    while j < stream.length() && stream[j].t < t {
      j += 1
    }
    if j < stream.length() && stream[j].t == t {
      poses.push(Some(stream[j]))
      exact += 1
      continue
    }
    if j == 0 || j == stream.length() {
      poses.push(None)
      audit.push({ "t_ns": t.to_string(), "reason": "outside_stream" })
      continue
    }
    let l = stream[j - 1]
    let r = stream[j]
    guard gap(l.t, r.t) is Some(span) && span <= max_gap else {
      poses.push(None)
      audit.push({
        "t_ns": t.to_string(),
        "reason": "gap_too_large",
        "left": l.line,
        "right": r.line,
      })
      continue
    }
    let w = (t - l.t).to_double() / span.to_double()
    let rot = match (l.rot, r.rot) {
      (Some(a), Some(b)) => Some(slerp(a, b, w))
      _ => None
    }
    let p = l.p.scale(1 - w).add(r.p.scale(w))
    poses.push(
      Some({
        t,
        p,
        rot,
        source: "\{l.source}#\{l.line}~\{r.source}",
        line: r.line,
        normalized: l.normalized || r.normalized,
      }),
    )
    audit.push({
      "t_ns": t.to_string(),
      "left": l.line,
      "right": r.line,
      "weight": w,
      "span_ns": span.to_string(),
    })
    generated += 1
  }
  let count = generated + exact
  {
    poses,
    diagnostics: {
      "method": "bounded_slerp",
      "max_gap_ns": max_gap.to_string(),
      "exact": exact,
      "interpolated": generated,
      "matched": count,
      "input": stream.length(),
      "unmatched_axis": axis.length() - count,
      "match_rate": if axis.is_empty() {
        0.0
      } else {
        count.to_double() / axis.length().to_double()
      },
      "audit": @json.to_json(audit),
    },
  }
}
