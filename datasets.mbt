///|
/// KITTI odometry stores three rows of a camera-to-world pose per frame.
/// Correct small text-rounding errors after rejecting reflections and shear.
fn kitti_rotation(a : Array[V]) -> (Array[V], Bool) raise {
  let gram = mul(a, transpose(a))
  let unit = eye()
  let mut error = 0.0
  for i in 0..<3 {
    error = error.max(gram[i].sub(unit[i]).norm())
  }
  guard error < 1.0e-3 && det(a) > 0 else { fail("invalid KITTI rotation") }
  // Two Newton-Schulz polar steps converge to roundoff inside this bound.
  let mut r = a
  for _ in 0..<2 {
    let g = mul(r, transpose(r))
    r = mul(Array::makei(3, i => unit[i].scale(1.5).sub(g[i].scale(0.5))), r)
  }
  (r, error > 1.0e-12)
}

///|
fn dataset(
  text : String,
  g : Input,
  offset : Int64,
) -> Map[String, Array[Pose]] raise {
  let kitti = g.format == "kitti"
  let stream : Array[Pose] = []
  let fields : Array[StringView] = Array::make(17, "")
  let mut line = 0
  for row in document_text(text).split("\n") {
    line += 1
    let s = row.trim()
    if s.is_empty() || s.has_prefix("#") {
      continue
    }
    try {
      let (t, p, r, normalized) = if kitti {
        split_row(s, true, fields, 12)
        let m = Array::makei(3, i => {
          v(
            number(fields[i * 4]),
            number(fields[i * 4 + 1]),
            number(fields[i * 4 + 2]),
          )
        })
        let (r, corrected) = kitti_rotation(m)
        (
          stream.length().to_int64() * 100000000L,
          v(number(fields[3]), number(fields[7]), number(fields[11])),
          r,
          corrected,
        )
      } else {
        // EuRoC state_groundtruth_estimate0/data.csv has 17 columns (wxyz).
        split_row(s, false, fields, 17)
        for i in 0..<17 {
          fields[i] = fields[i].trim()
        }
        let t = ns(fields[0].to_owned())
        let p = v(number(fields[1]), number(fields[2]), number(fields[3]))
        for i in 8..<17 {
          ignore(number(fields[i]))
        }
        fields[8] = fields[4]
        let (r, n) = quaternion(fields, 5)
        (t, p, r, n)
      }
      let t = shift(t, offset)
      if !stream.is_empty() && stream[stream.length() - 1].t >= t {
        fail("non-increasing time")
      }
      stream.push({ t, p, rot: Some(r), normalized, line, source: g.path, })
    } catch {
      e => fail("\{g.path}:\{line}: \{e}")
    }
  }
  if stream.is_empty() {
    fail("\{g.path}: empty")
  }
  Map([(g.id, stream)])
}
