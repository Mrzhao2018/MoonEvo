///|
fn bench() -> Unit raise {
  let args = @env.args()
  guard args is [_, dest] else { fail("bench needs a new directory") }
  @fs.create_dir(dest)
  let cfg = @e.example("tetra")
  println("frames,parse_ms,compute_and_csv_ms,render_write_ms")
  for n in [320, 10000] {
    let a = @e.tetra(false, count=n)
    let b = @e.tetra(true, count=n)
    for _ in 0..<3 {
      let t = @env.now()
      let x = @e.parse(a, "reference.csv")
      let y = @e.parse(b, "estimate.csv")
      let u = @env.now()
      let buf = StringBuilder()
      let r = @e.evaluate(cfg, x, y, @e.trace("", ""), fn(s) {
        buf.write_string(s)
      })
      let w = @env.now()
      @fs.write_string_to_file(dest + "/samples.csv", buf.to_string())
      @fs.write_string_to_file(dest + "/summary.json", r.summary.stringify())
      @fs.write_string_to_file(
        dest + "/alignment.json",
        r.alignment.stringify(),
      )
      @fs.write_string_to_file(dest + "/overview.svg", @e.overview(r, cfg))
      println("\{n},\{u-t},\{w-u},\{@env.now()-w}")
    }
  }
}

///|
fn main {
  bench() catch {
    e => {
      println(e.to_string())
      @env.exit(1)
    }
  }
}
