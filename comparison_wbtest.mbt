///|
test "comparison respects sync mode, interpolation bound and evo query side" {
  let stream = fn(last : Bool) raise {
    parse(
      "t_ns,robot_id,x,y,z\n0,A,0,0,0\n10,A,1,0,0\n20,A,2,0,0" +
      (if last { "\n30,A,3,0,0" } else { "" }),
      "r",
    )
  }
  let run = fn(evo : Bool, bound : Int64?, longer : Bool) raise {
    let csv = StringBuilder()
    let r = evaluate(
      { ..example("pair"), alignment: "none", },
      stream(false),
      stream(longer),
      trace("", ""),
      fn(row) { csv.write_string(row) },
      evo_sync=evo,
      interpolate_ns?=bound,
    )
    (r.summary, csv.to_string())
  }
  let (a, csv) = run(false, None, false)
  let (b, _) = run(false, Some(10L), false)
  let (c, _) = run(false, Some(20L), false)
  let (d, _) = run(true, None, false)
  let (e, _) = run(true, None, true)
  for (x, y) in [(a, b), (b, c), (a, d), (d, e)] {
    ignore(compare_reports([("one", x, csv), ("two", x, csv)]))
    assert_true(
      (Some(compare_reports([("one", x, csv), ("two", y, csv)])) catch {
        _ => None
      })
      is None,
    )
  }
}

///|
test "comparison checks actual inclusive endpoints and accepts legacy summaries" {
  let stream = parse(
    "t_ns,robot_id,x,y,z\n0,A,0,0,0\n10,A,1,0,0\n20,A,2,0,0\n30,A,3,0,0", "poses",
  )
  let csv = StringBuilder()
  let r = evaluate(
    { ..example("pair"), alignment: "none", eval_ns: ["5", "30"], },
    stream,
    stream,
    trace("", ""),
    fn(row) { csv.write_string(row) },
  )
  let rows = csv.to_string()
  guard r.summary is Object(summary) else { fail("missing summary") }
  assert_true(summary["evaluation_start_ns"] == Json::string("10"))
  assert_true(summary["evaluation_last_ns"] == Json::string("20"))
  ignore(load_run("valid", r.summary, rows))
  // Preserve every metric value, sample count and ordering while moving a
  // complete tick by one nanosecond.
  for (tick, moved) in [("10", "11"), ("20", "21")] {
    let wrong = rows.replace_all(old="\n" + tick + ",", new="\n" + moved + ",")
    assert_true(
      (Some(load_run("mismatched", r.summary, wrong)) catch { _ => None })
      is None,
    )
  }
  summary.remove("evaluation_start_ns")
  summary.remove("evaluation_last_ns")
  ignore(load_run("legacy", r.summary, rows))
}
