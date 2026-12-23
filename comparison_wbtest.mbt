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
