///|
test "ns precision, early tie, no reuse" {
  let d = parse(
      " # x\n1700000000.000000001 1  2 3 0 0 0 -2\n1700000000.000000003\t1 2 3 0 0 0 1",
      "a",
      tum_id="01",
    )["01"]
  let t = 1700000000000000002L
  let s = associate([t, t + 1L, t + 2L], d, 1L)
  assert_true(s.poses[0].unwrap().line == 2 && s.poses[2] is None)
  assert_true(s.poses[0].unwrap().normalized)
  assert_true(rpe(d[0], d[1], d[1], d[0]) == Some(0.0))
  assert_true(!within(@int64.MIN_VALUE, @int64.MAX_VALUE, @int64.MAX_VALUE))
}

///|
test "reject malformed input" {
  for
    bad in [
      "0,a,1,2,3\n0,a,1,2,3", "2,a,1,2,3\n1,a,1,2,3", "1,a,NaN,2,3", "1,a,1",
    ] {
    let r = Some(parse("t_ns,robot_id,x,y,z\n" + bad, "bad")) catch {
      _ => None
    }
    assert_true(r is None)
  }
  assert_true((Some(seconds("1.0000000001")) catch { _ => None }) is None)
  assert_true((Some(shift(@int64.MAX_VALUE, 1L)) catch { _ => None }) is None)
  assert_true(
    (Some(parse("1 0 0 0 0 0 0 0", "bad", tum_id="1")) catch { _ => None })
    is None,
  )
  assert_true(stats([1, 3], 2).p95 == Some(2.9))
}

///|
test "statistics preserve small signed residuals and finite scaled RMS" {
  assert_eq(stats([-1.0e16, 1, 1.0e16], 3).mean.unwrap(), 1.0 / 3.0)
  for n in [1.0e200, 1.0e-200] {
    assert_eq(stats([n, -n], 2).rmse.unwrap(), n)
  }
}

///|
test "finite extreme statistics and stable vector length" {
  let wide = stats([-1.0e308, 1.0e308], 2)
  assert_eq(wide.median, Some(0.0))
  assert_true(wide.p95.unwrap().is_finite())
  assert_eq(stats([1.0e308, 1.0e308], 2).mean, Some(1.0e308))
  for n in [1.0e200, 1.0e-200] {
    assert_true((v(3 * n, 4 * n, 0).norm() / n - 5).abs() < 1.0e-12)
  }
}

///|
test "a UTF-8 BOM at the start of a document preserves source lines" {
  let bom = "\u{FEFF}"
  let csv = "t_ns,robot_id,x,y,z\r\n1,A,2,0,0\r\n"
  assert_eq(parse(bom + csv, "csv")["A"][0].line, 2)
  let tum = "# stamp pose\r\n-0.000000001 1 2 3 0 0 0 1"
  let p = parse(bom + tum, "tum", tum_id="A")["A"][0]
  assert_eq(p.t, -1L)
  assert_eq(p.line, 2)
  let cfg = decode(bom + @json.to_json(example("pair")).stringify())
  assert_eq(cfg.anchor, "A")
  assert_true((Some(parse(bom + bom + csv, "bad")) catch { _ => None }) is None)
}

///|
test "evo sync consumes the shorter axis, reuses neighbours, and breaks ties early" {
  let r = parse(
    "t_ns,robot_id,x,y,z\n0,A,0,0,0\n10,A,1,0,0\n20,A,2,0,0\n30,A,3,0,0", "r",
  )
  let x = parse("t_ns,robot_id,x,y,z\n1,A,0,0,0\n5,A,0,0,0\n40,A,0,0,0", "x")
  let (ticks, reference, est) = evo_pairs(r["A"], x["A"], 5L)
  assert_eq(ticks, [1L, 5L])
  assert_eq(reference.poses[1].unwrap().t, 0L)
  assert_eq(est.poses[1].unwrap().t, 5L)
  let (other, _, _) = evo_pairs(x["A"], r["A"], 5L)
  assert_eq(ticks, other)
  let cfg = {
    ..example("pair"),
    alignment: "none",
    tolerance_ns: "5",
    max_span_ns: "5",
  }
  let m = evaluate_stream(cfg, r, x, trace("", ""), evo_sync=true)
  assert_eq(m.metrics["raw:A"].valid, 2)
  assert_true(m.metrics["raw:A"].rmse == Some(0.0))
  assert_true(
    (Some(
      evaluate_stream(
        cfg,
        r,
        x,
        trace("", ""),
        evo_sync=true,
        interpolate_ns=5L,
      ),
    ) catch {
      _ => None
    })
    is None,
  )
}
