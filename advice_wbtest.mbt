///|
fn member_advice(report : Report, id : String) -> Array[Json] raise {
  guard report.summary is { "quality": { "robots": Object(robots), .. }, .. } &&
    robots[id] is { "advice": Array(notes), .. } else {
    fail("missing advice")
  }
  notes
}

///|
test "preflight differentiates touching, disjoint and partial ranges at one ns resolution" {
  let start = 1700000000000000001L
  let refs = { "A": quality_poses([start, start + 10L]) }
  let cfg = example("pair")
  assert_true(
    trajectory_quality(cfg, refs, refs)
    is { "robots": { "A": { "advice": [], .. }, .. }, .. },
  )
  for
    (delta, code) in [
      (9L, "partial_overlap"),
      (10L, "point_overlap"),
      (11L, "no_overlap"),
    ] {
    let est = { "A": quality_poses([start + delta, start + delta + 10L]) }
    guard trajectory_quality(cfg, refs, est)
      is {
        "robots": {
          "A": {
            "advice": [
              {
                "code": String(found),
                "scope": "input",
                "level": String(level),
                ..
              },
            ],
            ..
          },
          ..
        },
        ..
      } else {
      fail("expected one range finding")
    }
    assert_eq(found, code)
    assert_eq(level, if delta < 10L { "info" } else { "warning" })
  }
}

///|
test "preflight names missing streams and preserves independent warnings" {
  let cfg = {
    ..example("pair"),
    estimate: [{ ..input("actual.csv", "test"), frame: "local", }],
  }
  let refs = {
    "A": quality_poses([0L, 10L, 20L, 51L]),
    "B": quality_poses([1L]),
  }
  let est = {
    "A": quality_poses([0L, 10L, 20L, 50L]),
    "C": quality_poses([1L, 1L]),
  }
  assert_true(
    trajectory_quality(cfg, refs, est)
    is {
      "robots": {
        "A": {
          "advice": [
            {
              "code": "long_gaps",
              "evidence": "参考轨迹有 1 处长间隔，最长 31 ns。",
              ..
            },
            { "code": "frame_mismatch", .. },
            { "code": "partial_overlap", "level": "info", .. },
          ],
          ..
        },
        "B": { "advice": [{ "code": "missing_estimate", .. }, ..], .. },
        "C": {
          "advice": [
            { "code": "missing_reference", .. },
            { "code": "invalid_order", .. },
            ..,
          ],
          ..
        },
        ..
      },
      ..
    },
  )
}

///|
test "one-to-one diagnostics separate full association from window and count both missing only once" {
  let cfg = { ..example("pair"), alignment: "none", tolerance_ns: "2", }
  let a = quality_poses([0L, 10L, 20L, 30L, 40L, 50L])
  let refs = { "A": a, "B": quality_poses([0L, 20L, 40L, 50L]) }
  let est = { "A": a, "B": quality_poses([0L, 10L, 39L, 50L]) }
  let report = evaluate_stream(cfg, refs, est, trace("", ""))
  assert_eq(report.metrics["raw:B"].valid, 2)
  assert_true(member_advice(report, "A").is_empty())
  assert_true(
    member_advice(report, "B")
    is [
      { "scope": "sync", "code": "unmatched_axis", .. },
      { "scope": "sync", "code": "unmatched_axis", .. },
      {
        "scope": "evaluation",
        "code": "missing_observations",
        "evidence": "评估窗口有 3 帧缺测，仅缺参考 1 帧，仅缺估计 1 帧，双侧均缺 1 帧。",
        ..
      },
      {
        "scope": "evaluation",
        "code": "span_exceeded",
        "evidence": "评估窗口有 1 帧两侧均已配对，但时差超过 0 ns。",
        ..
      },
    ],
  )
  let segment = evaluate_stream(
    cfg,
    refs,
    est,
    trace("", ""),
    segment_ns=(40L, 50L),
  )
  assert_true(
    member_advice(segment, "B")
    is [
      { "scope": "sync", .. },
      { "scope": "sync", .. },
      { "scope": "evaluation", "code": "span_exceeded", .. },
    ],
  )
  let md = publications(segment)["report.md"]
  assert_true(md.contains("B · 全程配对 · 关注"))
  assert_true(md.contains("B · 评估窗口 · 关注"))
  assert_false(md.contains("帧缺测"))
}

///|
test "interpolation advice distinguishes out-of-range queries, blocked spans and generated samples" {
  let cfg = { ..example("pair"), alignment: "none", }
  let refs = { "A": quality_poses([0L, 10L, 20L, 30L, 40L]) }
  let est = { "A": quality_poses([10L, 30L]) }
  let r = evaluate_stream(cfg, refs, est, trace("", ""), interpolate_ns=19L)
  assert_true(
    member_advice(r, "A")
    is [
      {
        "code": "outside_stream",
        "evidence": "2 个锚机时刻超出估计轨迹范围，无法插值。",
        ..
      },
      {
        "code": "gap_too_large",
        "evidence": "估计轨迹在 1 个锚机时刻的插值跨度超过 19 ns。",
        ..
      },
      { "code": "missing_observations", .. },
      { "code": "partial_overlap", "level": "info", .. },
    ],
  )
  let segment = evaluate_stream(
    cfg,
    refs,
    est,
    trace("", ""),
    interpolate_ns=20L,
    segment_ns=(10L, 30L),
  )
  assert_eq(segment.metrics["raw:A"].valid, 3)
  assert_true(
    member_advice(segment, "A")
    is [
      { "code": "outside_stream", "scope": "sync", .. },
      { "code": "partial_overlap", .. },
      { "code": "interpolated", "scope": "sync", "level": "info", .. },
    ],
  )
}

///|
test "evo advice reports unmatched queries once, even with full evaluation coverage" {
  let cfg = {
    ..example("pair"),
    alignment: "none",
    tolerance_ns: "2",
    max_span_ns: "2",
  }
  let ticks = quality_poses([0L, 10L, 20L])
  let query = quality_poses([0L, 1L, 20L, 30L])
  let r = evaluate_stream(
    cfg,
    { "A": ticks },
    { "A": query },
    trace("", ""),
    evo_sync=true,
  )
  assert_eq(r.metrics["raw:A"].valid, 2)
  assert_true(
    member_advice(r, "A")
    is [
      {
        "code": "evo_unmatched",
        "scope": "sync",
        "evidence": "evo 近邻在 3 个参考查询中有 1 个未匹配。",
        ..
      },
      { "code": "partial_overlap", .. },
    ],
  )
  let reuse = evaluate_stream(
    cfg,
    { "A": ticks },
    { "A": quality_poses([0L, 2L, 6L]) },
    trace("", ""),
    evo_sync=true,
  )
  assert_eq(reuse.metrics["raw:A"].valid, 2)
  assert_true(
    member_advice(reuse, "A")
    is [
      { "code": "evo_reuse", "level": "warning", .. },
      {
        "code": "evo_unmatched",
        "scope": "sync",
        "evidence": "evo 近邻在 3 个估计查询中有 1 个未匹配。",
        ..
      },
      { "code": "partial_overlap", .. },
    ],
  )
}

///|
test "diagnostic durations stay exact and readable" {
  assert_eq(advice_duration("0"), "0 ns")
  assert_eq(advice_duration("1001"), "1.001 µs")
  assert_eq(advice_duration("548000000"), "548 ms")
  assert_eq(advice_duration("11944000000"), "11.944 s")
  assert_eq(advice_duration("18446744073709551615"), "18446744073.709551615 s")
}
