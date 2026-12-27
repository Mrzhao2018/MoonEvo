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
        "evidence": "评估窗口有 3 个时刻未配齐样本，其中仅参考侧 1 个，仅估计侧 1 个，两侧均未配到 1 个。",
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
  assert_false(md.contains("未配齐样本"))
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
        "evidence": "evo 近邻在 3 个参考查询中有 1 个未匹配。在估计时间范围内 1 个。",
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
        "evidence": "evo 近邻在 3 个估计查询中有 1 个未匹配。在参考时间范围内 1 个。",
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

///|
test "only failed evo queries count towards the candidate range breakdown" {
  // Both queries just outside the range by exactly 2 ns match an endpoint.
  let candidates = quality_poses([10L, 11L, 12L, 18L, 19L, 20L])
  let queries = quality_poses([7L, 8L, 15L, 22L, 23L])
  for query_ref in [true, false] {
    let (ticks, r, x) = if query_ref {
      evo_pairs(queries, candidates, 2L)
    } else {
      evo_pairs(candidates, queries, 2L)
    }
    assert_true(ticks is [8L, 22L])
    for stream in [r, x] {
      assert_true(
        stream.diagnostics
        is {
          "unmatched_axis": 3,
          "unmatched_by_range": { "before": 1, "inside": 1, "after": 1, .. },
          ..
        },
      )
    }
    let notes = []
    sync_advice(notes, "参考", r.diagnostics, 2L)
    sync_advice(notes, "估计", x.diagnostics, 2L)
    guard notes is [{ "code": "evo_unmatched", "evidence": String(e), .. }] else {
      fail("expected exactly one query diagnostic")
    }
    let side = if query_ref { "估计" } else { "参考" }
    assert_true(
      e.contains(
        "早于\{side}起点 1 个，在\{side}时间范围内 1 个，晚于\{side}终点 1 个",
      ),
    )
  }
}

///|
test "one-to-one advice explains the sample limit when every keyframe matched" {
  let cfg = { ..example("pair"), alignment: "none", }
  let report = evaluate_stream(
    cfg,
    { "A": quality_poses([0L, 10L, 20L, 30L, 40L]) },
    { "A": quality_poses([0L, 20L, 40L]) },
    trace("", ""),
  )
  assert_eq(report.metrics["raw:A"].valid, 3)
  guard member_advice(report, "A")
    is [
      { "code": "unmatched_axis", "suggestion": String(action), .. },
      {
        "code": "missing_observations",
        "evidence": "评估窗口内有 2 个时刻未配到估计样本。",
        ..
      },
    ] else {
    fail("unexpected sparse track advice")
  }
  assert_true(action.contains("至少有 2 个时刻无法配对"))
}
