///|
test "paired chart uses actual reference tracks, stable null diagnostics" {
  let cfg = example("pair")
  let r = evaluate(
    cfg,
    parse(pair(false), "r"),
    parse(pair(true), "x"),
    trace("", ""),
    fn(_) { () },
  )
  let svg = overview(r, cfg)
  assert_true(svg.split("stroke-dasharray=").to_array().length() == 6)
  assert_true(
    r.plots["ref:A"].length() == 201 && r.plots["ref:B"].length() == 201,
  )
  assert_true(!svg.contains("d=''"))
  assert_true(stats([], 0).json().stringify().contains("\"rmse\":null"))
}

///|
test "configured span, requested pair and dropped input provenance" {
  let cfg = {
    ..example("pair"),
    alignment: "none",
    max_span_ns: "1",
    tolerance_ns: "1",
    pairs: [["A", "B"]],
  }
  let text = "t_ns,robot_id,x,y,z\n10,A,0,0,0\n10,B,0,1,0\n20,A,0,0,1\n20,B,0,1,1"
  let alt = "t_ns,robot_id,x,y,z\n0,A,0,0,0\n9,A,0,0,0\n11,B,0,1,0\n20,A,0,0,1\n20,B,0,1,1"
  let r = evaluate(cfg, parse(text, "r"), parse(alt, "x"), trace("", ""), fn(
    _,
  ) {
    ()
  })
  assert_true(r.metrics["distance:A|B"].valid == 1)
  assert_true(r.metrics["raw:team"].valid == 4)
  assert_true(r.summary.stringify().contains("\"reason\":\"expired\""))
}

///|
test "single clock and strict input configuration" {
  let a = example("pair")
  let other = { ..a.reference[0], frame: "local", }
  let bad = { ..a, reference: a.reference + [other], }
  assert_true(
    (Some(decode(@json.to_json(bad).stringify())) catch { _ => None }) is None,
  )
  let dup = { ..a, pairs: [["A", "B"], ["B", "A"]], }
  let s = parse(pair(false), "s")
  assert_true(
    (Some(evaluate(dup, s, s, trace("", ""), fn(_) { () })) catch { _ => None })
    is None,
  )
}

///|
test "SVG path coordinates retain the exact short decimal representation" {
  let out = StringBuilder()
  for value in [-1.25, 0.0, 1.0, 9.9996, 99.9995, 342.0, 999.0, 1000.0] {
    out.reset()
    pixel(out, value)
    assert_eq(out.to_string(), short(value))
  }
  for k in 0..<1000 {
    let value = 101.0 + k.to_double() / 1000.0
    out.reset()
    pixel(out, value)
    assert_eq(out.to_string(), short(value))
  }
}
