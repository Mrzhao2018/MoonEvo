// Black-box test, using only the package's public API.

///|
test "shared transform removes a global change of frame" {
  let source = @moonevo.parse(@moonevo.pair(false), "reference.csv")
  let moved = Map([])
  let rotation = [
    @moonevo.v(0, -1, 0),
    @moonevo.v(1, 0, 0),
    @moonevo.v(0, 0, 1),
  ]
  let tf = @moonevo.Transform::{
    r: rotation,
    t: @moonevo.v(3, -4, 2),
    count: 0,
    rank: 3,
  }
  for k, v in source {
    moved[k] = v.map(p => tf.pose(p))
  }
  let r = @moonevo.evaluate(
    @moonevo.example("pair"),
    source,
    moved,
    @moonevo.trace("", ""),
    fn(_) { () },
  )
  for k in ["shared:team", "rpe:A", "distance_abs:A|B"] {
    assert_true(r.metrics[k].rmse.unwrap() < 1.0e-8)
  }
}

///|
test "optional stream preserves analysis and propagates consumer failure" {
  let a = @moonevo.parse(@moonevo.timing(false), "reference.csv")
  let b = @moonevo.parse(@moonevo.timing(true), "estimate.csv")
  let tr = @moonevo.trace("", "")
  let cfg = @moonevo.example("timing")
  let compact = @moonevo.evaluate_stream(cfg, a, b, tr)
  let mut rows = 0
  let full = @moonevo.evaluate_stream(cfg, a, b, tr, emit=fn(_) { rows += 1 })
  assert_eq(rows, 1200)
  assert_true(full.summary == compact.summary)
  let aborted = Some(
    @moonevo.evaluate_stream(cfg, a, b, tr, emit=fn(_) raise {
      rows += 1
      if rows == 1204 {
        fail("sink closed")
      }
    }),
  ) catch {
    _ => None
  }
  assert_true(aborted is None)
  assert_eq(rows, 1204)
}

///|
test "evaluate text uses actual IDs and config offsets" {
  let a = "t_ns,robot_id,x,y,z,qx,qy,qz,qw\n0,Z,0,0,0,0,0,0,1\n1,Z,1,0,0,0,0,0,1\n"
  let r = @moonevo.evaluate_text(a, a)
  assert_eq(r.metrics["rpe:Z"].rmse.unwrap(), 0.0)
  let t = "0 0 0 0 0 0 0 1\n1 1 0 0 0 0 0 1\n"
  let u = @moonevo.evaluate_text(t, t, tum_id="U")
  assert_eq(u.metrics["rpe:U"].rmse.unwrap(), 0.0)
  let g = @moonevo.input("test.csv", "memory")
  let cfg = {
    ..@moonevo.example("pair"),
    anchor: "Z",
    alignment: "none",
    estimate: [{ ..g, offset_ns: "-2", }],
  }
  let b = a
    .replace_all(old="\n0,", new="\n2,")
    .replace_all(old="\n1,", new="\n3,")
  let v = @moonevo.evaluate_text(
    a,
    b,
    config_json=@json.to_json(cfg).stringify(),
  )
  assert_eq(v.metrics["rpe:Z"].rmse.unwrap(), 0.0)
  assert_true(
    (Some(@moonevo.load_sources([g, g], fn(_) { a })) catch { _ => None })
    is None,
  )
  assert_true(
    (Some(@moonevo.evaluate_text(a, a, config_json="{}")) catch { _ => None })
    is None,
  )
  assert_true(
    (Some(@moonevo.evaluate_text(t, t, tum_id="")) catch { _ => None }) is None,
  )
}

///|
test "invalid settings never call the samples sink" {
  let cfg = @moonevo.example("pair")
  let a = @moonevo.parse(@moonevo.pair(false), "a.csv")
  let tr = @moonevo.trace("", "")
  let mut rows = 0
  let bad = Some(
    @moonevo.evaluate_stream(cfg, a, a, tr, threshold_m=0.0, emit=fn(_) {
      rows += 1
    }),
  ) catch {
    _ => None
  }
  assert_true(bad is None)
  assert_eq(rows, 0)
  let other = { ..cfg.estimate[0], clock: "unrelated", }
  for
    c in [
      { ..cfg, eval_ns: ["-100", "-1"], },
      { ..cfg, estimate: [other], },
      { ..cfg, reference: [], },
      { ..cfg, estimate: [], },
    ] {
    let r = Some(
      @moonevo.evaluate_stream(c, a, a, tr, emit=fn(_) { rows += 1 }),
    ) catch {
      _ => None
    }
    assert_true(r is None)
    assert_eq(rows, 0)
  }
}

///|
test "comparison rejects incomplete or mismatched samples" {
  let track = "t_ns,robot_id,x,y,z\n0,A,0,0,0\n1,A,1,0,0\n"
  let buf = StringBuilder()
  let r = @moonevo.evaluate_text(track, track, emit=fn(s) {
    buf.write_string(s)
  })
  let csv = buf.to_string()
  let first = ("base", r.summary, csv)
  ignore(@moonevo.compare_reports([first, first]))
  let header = csv.split("\n").to_array()[0].to_owned()
  for
    text in [
      "",
      header,
      csv.split("1,A,raw").to_array()[0].to_owned(),
      csv.replace_all(old="1,A,raw,0,", new="1,A,raw,9,"),
    ] {
    let result = Some(
      @moonevo.compare_reports([first, ("bad", r.summary, text)]),
    ) catch {
      _ => None
    }
    assert_true(result is None)
  }
}
