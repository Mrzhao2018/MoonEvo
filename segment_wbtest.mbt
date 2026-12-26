///|
fn segment_samples(
  ticks : Array[Int64],
  x : Double,
) -> Map[String, Array[Pose]] {
  {
    "A": ticks.map(t => {
      t,
      p: v(x, 0, 0),
      rot: None,
      line: 1,
      source: "segment",
      normalized: false,
    }),
  }
}

///|
test "zooming in on a long gap keeps events and derivatives disconnected" {
  let ticks = [0L, 10L, 20L, 200L, 210L]
  let s = evaluate_stream(
    { ..example("pair"), alignment: "none", },
    segment_samples(ticks, 0),
    segment_samples(ticks, 1),
    trace("", ""),
    segment_ns=(20L, 200L),
  )
  assert_true(
    s.summary
    is {
      "events": [
        { "first_ns": "20", "end": "gap", "duration_s": 0, .. },
        { "first_ns": "200", "end": "open", "duration_s": 0, .. },
      ],
      "control": {
        "A": {
          "velocity_samples": 0,
          "acceleration_samples": 0,
          "sampling": {
            "period_ns": "10",
            "segments": 2,
            "grid_count": 0,
            "method": "insufficient",
            ..
          },
          ..
        },
        ..
      },
      ..
    },
  )
}

///|
test "segment cadence comes from the evaluation window and includes three periods" {
  // The full input period is 1 ns, the evaluation period is 10 ns and
  // the only interval inside the segment is exactly 30 ns.
  let ticks = [0L, 1L, 2L, 3L, 4L, 5L, 6L, 10L, 20L, 50L, 60L]
  let s = evaluate_stream(
    { ..example("pair"), alignment: "none", eval_ns: ["10", "61"], },
    segment_samples(ticks, 0),
    segment_samples(ticks, 1),
    trace("", ""),
    segment_ns=(20L, 50L),
  )
  assert_true(
    s.summary
    is {
      "events": [{ "first_ns": "20", "last_ns": "50", "end": "open", .. }],
      "control": {
        "A": {
          "velocity_samples": 1,
          "sampling": {
            "period_ns": "10",
            "segments": 1,
            "grid_count": 4,
            "method": "resampled",
            ..
          },
          ..
        },
        ..
      },
      ..
    },
  )
}

///|
test "only an explicit segment can report a completely missing window" {
  let r = segment_samples([0L, 10L, 20L, 30L, 40L], 0)
  let x = segment_samples([0L, 40L], 0)
  let cfg = { ..example("pair"), alignment: "none", eval_ns: ["10", "40"], }
  let tr = trace("", "")
  assert_true(
    (Some(evaluate_stream(cfg, r, x, tr)) catch { _ => None }) is None,
  )
  let s = evaluate_stream(cfg, r, x, tr, segment_ns=(10L, 30L))
  let raw = s.metrics["raw:team"]
  assert_true(raw.valid == 0 && raw.total == 3 && raw.rmse is None)
  assert_true(
    s.summary
    is {
      "frames": 3,
      "complete": 0,
      "events": [
        { "kind": "missing", "first": 0, "last": 2, "end": "open", .. },
      ],
      ..
    },
  )
  for bounds in [(0L, 10L), (10L, 40L), (10L, 21L), (30L, 20L)] {
    let invalid = Some(evaluate_stream(cfg, r, x, tr, segment_ns=bounds)) catch {
      _ => None
    }
    assert_true(invalid is None)
  }
}

///|
test "a single frame retains the configured fit without borrowing earlier motions" {
  let cfg = { ..example("pair"), fit_ns: ["0", "1000000000"], }
  let r = parse(pair(false), "ref")
  let x = parse(pair(true), "est")
  let tr = trace("", "")
  let full = evaluate_stream(cfg, r, x, tr)
  let t = 2000000000L
  let s = evaluate_stream(cfg, r, x, tr, segment_ns=(t, t))
  assert_true(s.alignment == full.alignment)
  assert_eq(s.metrics["shared:team"].valid, 2)
  assert_eq(s.metrics["rpe:A"].reason, Some("insufficient_frames"))
  assert_true(
    s.summary
    is {
      "frames": 1,
      "control": { "A": { "velocity_samples": 0, .. }, .. },
      ..
    },
  )
}

///|
test "trace fallback count is local to the selected ticks" {
  let poses = parse(tetra(false), "reference")
  let tr : Trace = { lines: Map([]), fallback: Map([]), }
  for i, pose in poses["1"] {
    tr.lines[pose.t] = i + 1
  }
  let ticks = poses["1"].map(p => p.t)
  for i in [1, 2, 5] {
    tr.fallback[ticks[i]] = "7"
  }
  let s = evaluate_stream(
    example("tetra"),
    poses,
    poses,
    tr,
    segment_ns=(ticks[2], ticks[4]),
  )
  assert_true(s.summary is { "fallback_events": 1, "frames": 3, .. })
}
