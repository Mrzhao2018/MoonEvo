///|
/// Sweep additive offsets on a single estimate stream, keeping the reference
/// ticks fixed. Compare both each candidate's support and their intersection.
pub fn scan_offsets(
  reference : Array[Pose],
  estimate : Array[Pose],
  offsets : Array[Int64],
  tolerance : Int64,
  span : Int64,
  eval_ns~ : Array[String] = [],
  interpolate_ns? : Int64,
) -> Json raise {
  if offsets.is_empty() || span < 0L || tolerance < 0L {
    fail("invalid scan bounds")
  }
  let window = interval(eval_ns)
  let axis = reference.map(p => p.t)
  let indices : Array[Int32] = []
  for i, t in axis {
    if inside(t, window) {
      indices.push(i)
    }
  }
  if indices.is_empty() {
    fail("empty scan interval")
  }
  let errors : Array[Array[Double?]] = []
  let seen : Map[Int64, Bool] = Map([])
  for dt in offsets {
    if seen.contains(dt) {
      fail("duplicate offset")
    }
    seen[dt] = true
    let shifted : Array[Pose] = []
    for p in estimate {
      shifted.push({ ..p, t: shift(p.t, dt), })
    }
    let s = match interpolate_ns {
      None => associate(axis, shifted, tolerance)
      Some(bound) => interpolate(axis, shifted, bound)
    }
    let row : Array[Double?] = []
    for i in indices {
      if s.poses[i] is Some(x) && within(x.t, axis[i], span) {
        let e = x.p.sub(reference[i].p).norm()
        if !e.is_finite() || e > 1.0e145 {
          fail("scan numeric overflow")
        }
        row.push(Some(e))
      } else {
        row.push(None)
      }
    }
    errors.push(row)
  }
  let common : Array[Int32] = []
  for j in 0..<indices.length() {
    if errors.iter().all(r => r[j] is Some(_)) {
      common.push(j)
    }
  }
  let rows : Array[Json] = []
  for k, row in errors {
    let valid : Array[Double] = []
    for v in row {
      if v is Some(e) {
        valid.push(e)
      }
    }
    let shared = common.map(j => row[j].unwrap())
    rows.push({
      "offset_ns": offsets[k].to_string(),
      "valid": valid.length(),
      "coverage": valid.length().to_double() / indices.length().to_double(),
      "rmse_m": nullable(stats(valid, indices.length()).rmse),
      "common_rmse_m": nullable(stats(shared, common.length()).rmse),
    })
  }
  {
    "total": indices.length(),
    "common": common.length(),
    "common_times_ns": @json.to_json(
      common.map(j => axis[indices[j]].to_string()),
    ),
    "interpolate_ns": nullable(interpolate_ns.map(n => n.to_string())),
    "rows": @json.to_json(rows),
  }
}
