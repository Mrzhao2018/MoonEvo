///|
/// Canonical paired TUM files with frame indices as timestamps.
fn accuracy(folder : String) -> Unit raise {
  let load = fn(name : String) raise {
    @e.parse_bytes(
      @fs.read_file_to_bytes(folder + "/" + name + ".tum"),
      name,
      tum_id="A",
    )["A"]
  }
  let r = load("reference")
  let x = load("estimate")
  let n = r.length()
  guard n == x.length() && n >= 3 else { fail("need at least 3 paired poses") }
  for i in 0..<n {
    guard x[i].t == r[i].t &&
      x[i].t == i.to_int64() * 1000000000L &&
      x[i].rot is Some(_) &&
      r[i].rot is Some(_) else {
      fail("invalid pair")
    }
  }
  let a = x.map(p => p.p)
  let b = r.map(p => p.p)
  guard @e.fit(a, b) is Some(se) && @e.fit_similarity(a, b) is Some(sim) else {
    fail("degenerate trajectory")
  }
  let values : Map[String, Array[Double]] = Map([])
  for
    (key, poses) in [
      ("raw", x),
      ("se3", x.map(p => se.pose(p))),
      ("sim3", x.map(p => sim.pose(p))),
    ] {
    values[key + "_m"] = Array::makei(n, i => poses[i].p.sub(r[i].p).norm())
    values[key + "_deg"] = Array::makei(n, i => {
      @e.rotation_error_deg(r[i], poses[i]).unwrap()
    })
  }
  for k in [1, 10, 50] {
    if k >= n {
      continue
    }
    values["rpe\{k}_m"] = Array::makei(n - k, i => {
      @e.rpe(r[i], r[i + k], x[i], x[i + k]).unwrap()
    })
    values["rpe\{k}_deg"] = Array::makei(n - k, i => {
      @e.rotation_rpe_deg(r[i], r[i + k], x[i], x[i + k]).unwrap()
    })
  }
  let result : Json = {
    "scale": sim.scale,
    "series": @json.to_json(values),
    "rmse": @json.to_json(
      values.map(fn(_, v) { @e.stats(v, v.length()).rmse.unwrap() }),
    ),
  }
  @fs.write_string_to_file(folder + "/moon.json", result.stringify())
}
