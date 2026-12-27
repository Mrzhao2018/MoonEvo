///|
test "input quality table uses complete streams and supports legacy reports" {
  let cfg = {
    ..example("pair"),
    alignment: "none",
    eval_ns: ["100000000", "250000000"],
  }
  let reference = "t_ns,robot_id,x,y,z\n0,A,0,0,0\n100000000,A,1,0,0\n200000000,A,2,0,0\n300000000,A,3,0,0\n400000000,A,4,0,0"
  let est = "t_ns,robot_id,x,y,z\n100000000,A,1,0,0\n200000000,A,2,0,0\n300000000,A,3,0,0\n700000000,A,7,0,0"
  let r = evaluate_text(
    reference,
    est,
    config_json=@json.to_json(cfg).stringify(),
  )
  let md = publications(r)["report.md"]
  assert_true(md.contains("## 输入数据质量"))
  assert_true(md.contains("帧 · 完整帧 2"))
  assert_true(md.contains("|A|5 / 4|"))
  assert_true(
    md.contains(
      "|100000000 / 100000000|0 / 300000000|100000000 / 400000000|0 / 1|300000000|75|",
    ),
  )
  guard r.summary is Object(summary) else { fail("no summary") }
  assert_true(md.contains("### 诊断建议"))
  assert_true(md.contains("估计轨迹有 1 处长间隔"))
  guard summary["quality"] is { "robots": { "A": Object(row), .. }, .. } else {
    fail("missing quality")
  }
  row.remove("advice")
  let legacy = publications(r)["report.md"]
  assert_true(legacy.contains("## 输入数据质量"))
  assert_false(legacy.contains("### 诊断建议"))
  summary.remove("quality")
  let old = publications(r)["report.md"]
  assert_false(old.contains("## 输入数据质量"))
  assert_true(old.contains("## 采样与时移窗口"))
}

///|
test "quality report rounds rates without claiming complete time coverage" {
  let prefix = "t_ns,robot_id,x,y,z\n0,A,0,0,0\n3,A,1,0,0\n"
  let r = evaluate_text(prefix + "1000000,A,2,0,0", prefix + "999999,A,2,0,0")
  let md = publications(r)["report.md"]
  assert_true(md.contains("|333333333.333 / 333333333.333|"))
  assert_true(md.contains("|999999|>99.999|"))
}

///|
test "input quality table marks unavailable statistics and nominal time" {
  let one = "t_ns,robot_id,x,y,z\n0,A_1,0,0,0"
  let md = publications(evaluate_text(one, one))["report.md"]
  assert_true(
    md.contains(
      "|A&#95;1|1 / 1|— / —|— / —|— / —|— / —|— / —|0|—|",
    ),
  )
  let side = [{ ..input("poses.txt", "local"), format: "kitti", id: "A", }]
  let cfg = {
    ..example("pair"),
    reference: side,
    estimate: side,
    alignment: "none",
  }
  let pose = "1 0 0 0 0 1 0 0 0 0 1 0"
  let r = evaluate_text(pose, pose, config_json=@json.to_json(cfg).stringify())
  assert_true(publications(r)["report.md"].contains("名义 10 Hz"))
  assert_true(
    member_advice(r, "A")
    .iter()
    .any(note => {
      note is { "code": "nominal_time", "level": "info", "scope": "input", .. }
    }),
  )
}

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
