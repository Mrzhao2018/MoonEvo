///|
fn quality_poses(times : Array[Int64]) -> Array[Pose] {
  times.map(t => {
    t,
    p: v(0, 0, 0),
    rot: None,
    line: 1,
    source: "test",
    normalized: false,
  })
}

///|
test "quality measures complete shifted axes before evaluation and association" {
  let csv = "t_ns,robot_id,x,y,z\n0,A,0,0,0\n10000000,A,0,0,0\n20000000,A,0,0,0"
  let cfg = {
    ..example("pair"),
    estimate: [{ ..input("actual.csv", "test"), offset_ns: "5000000", }],
    eval_ns: ["0", "10000000"],
  }
  let refs = load_sources(cfg.reference, fn(_) { csv })
  let est = load_sources(cfg.estimate, fn(_) { csv })
  // No exact time matches, but 15 of the reference's 20 ms are overlapped.
  assert_true(
    trajectory_quality(cfg, refs, est)
    is {
      "nominal_time": false,
      "robots": {
        "A": {
          "reference": {
            "count": 3,
            "first_ns": "0",
            "last_ns": "20000000",
            "frequency_hz": 100,
            "period_ns": "10000000",
            "jitter_p95_ns": "0",
            ..
          },
          "estimate": { "first_ns": "5000000", "last_ns": "25000000", .. },
          "overlap_ns": "15000000",
          "overlap_fraction": 0.75,
          ..
        },
        ..
      },
      ..
    },
  )
}

///|
test "quality preserves single nanoseconds, lower median and strict long gap boundary" {
  let t = 1700000000000000001L
  let times = [0L, 8L, 18L, 28L, 40L, 70L, 101L].map(dt => t + dt)
  let (axis, _) = quality_axis(quality_poses(times))
  assert_true(
    axis
    is {
      "first_ns": "1700000000000000001",
      "last_ns": "1700000000000000102",
      "period_ns": "10",
      "long_gaps": 1,
      "max_gap_ns": "31",
      "jitter_p95_ns": "21",
      ..
    },
  )
  // The 19th of 20 ordered deviations is 1 ns. The 20th is 90 ns.
  let times = Array::makei(19, i => i.to_int64() * 10L)
  times.push(191L)
  times.push(291L)
  let (many, _) = quality_axis(quality_poses(times))
  assert_true(many is { "jitter_p95_ns": "1", "max_gap_ns": "100", .. })
  // With 40 intervals the two largest deviations come from opposite tails.
  let ticks = Array::makei(38, i => i.to_int64() * 100L)
  ticks.push(3701L)
  ticks.push(3901L)
  ticks.push(3993L)
  let (both, _) = quality_axis(quality_poses(ticks))
  assert_true(both is { "jitter_p95_ns": "8", "period_ns": "100", .. })
}

///|
test "quality keeps unpaired IDs and avoids inventing a rate for an isolated sample" {
  let refs = { "A": quality_poses([1L]), "B": quality_poses([0L, 20L]) }
  let est = { "A": quality_poses([1L, 2L]), "C": quality_poses([3L]) }
  assert_true(
    trajectory_quality(example("pair"), refs, est)
    is {
      "robots": {
        "A": {
          "overlap_fraction": Null,
          "overlap_ns": "0",
          "reference": {
            "count": 1,
            "period_ns": Null,
            "frequency_hz": Null,
            "long_gaps": Null,
            ..
          },
          "estimate": { "count": 2, "jitter_p95_ns": Null, "long_gaps": 0, .. },
          ..
        },
        "B": {
          "overlap_ns": Null,
          "estimate": { "count": 0, "first_ns": Null, .. },
          ..
        },
        "C": {
          "overlap_ns": Null,
          "reference": { "count": 0, "last_ns": Null, .. },
          ..
        },
        ..
      },
      ..
    },
  )
}

///|
test "quality reports invalid in-memory order without sorting or pairing the stream" {
  let refs = { "A": quality_poses([-1L, 0L]) }
  for times in [[0L, 1L, 1L], [2L, 1L, 0L]] {
    let est = { "A": quality_poses(times) }
    assert_true(
      trajectory_quality(example("pair"), refs, est)
      is {
        "robots": {
          "A": {
            "estimate": {
              "monotonic": false,
              "period_ns": Null,
              "max_gap_ns": Null,
              ..
            },
            "overlap_ns": Null,
            "overlap_fraction": Null,
            ..
          },
          ..
        },
        ..
      },
    )
  }
}

///|
test "quality preserves the full Int64 clock range and nominal KITTI time" {
  let full = { "A": quality_poses([@int64.MIN_VALUE, @int64.MAX_VALUE]) }
  assert_true(
    trajectory_quality(example("pair"), full, full)
    is {
      "robots": {
        "A": {
          "reference": {
            "period_ns": "18446744073709551615",
            "long_gaps": 0,
            ..
          },
          "overlap_ns": "18446744073709551615",
          "overlap_fraction": 1,
          ..
        },
        ..
      },
      ..
    },
  )
  let src = { ..input("poses.txt", "test"), format: "kitti", id: "A", }
  let cfg = { ..example("pair"), reference: [src], estimate: [src], }
  let refs = { "A": quality_poses([0L, 100000000L]) }
  for first in [100000000L, 200000000L] {
    let est = { "A": quality_poses([first, first + 100000000L]) }
    assert_true(
      trajectory_quality(cfg, refs, est)
      is {
        "nominal_time": true,
        "robots": { "A": { "overlap_ns": "0", "overlap_fraction": 0, .. }, .. },
        ..
      },
    )
  }
}
