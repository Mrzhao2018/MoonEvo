///|
/// Benchmark the library directly. Inputs are identical, pre-paired TUM timestamps.
fn paired(folder : String) -> Unit raise {
  let start = @env.now()
  let load = fn(name : String) raise {
    let path = folder + "/" + name + ".tum"
    @e.parse_bytes(@fs.read_file_to_bytes(path), name, tum_id="A")["A"]
  }
  let r = load("reference")
  let x = load("estimate")
  let n = r.length()
  guard n == x.length() && n >= 3 else { fail("invalid input length") }
  for i in 0..<n {
    guard r[i].t == x[i].t else { fail("unpaired timestamps") }
  }
  let ready = @env.now()
  let ape = fn(p : Array[@e.Pose]) {
    let errors = Array::makei(n, i => p[i].p.sub(r[i].p).norm())
    @e.stats(errors, n).rmse.unwrap()
  }
  let raw = ape(x)
  let a = @env.now()
  let relative = []
  for i in 1..<n {
    guard @e.rpe(r[i - 1], r[i], x[i - 1], x[i]) is Some(err) else {
      fail("missing orientation")
    }
    relative.push(err)
  }
  let rpe = @e.stats(relative, n - 1).rmse.unwrap()
  let b = @env.now()
  guard @e.fit(x.map(p => p.p), r.map(p => p.p)) is Some(tf) else {
    fail("degenerate")
  }
  // Still transform full poses, but only retain the scalar APE samples.
  let errors = Array::makei(n, i => tf.pose(x[i]).p.sub(r[i].p).norm())
  let aligned = @e.stats(errors, n).rmse.unwrap()
  let finish = @env.now()
  println(
    "\{n},\{ready-start},\{a-ready},\{b-a},\{finish-b},\{raw},\{rpe},\{aligned}",
  )
}
