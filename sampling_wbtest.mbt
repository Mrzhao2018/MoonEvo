///|
fn sample_row(p : Pose?) -> PoseRow {
  { columns: { "A": [p] }, index: 0, }
}

///|
test "different clocks are sampled only inside their overlapping timestamps" {
  let frames : Array[Frame] = []
  for i in 0..<18 {
    let t = 1700000000000000000L + i.to_int64() * 10000000L
    let p : Pose = {
      t,
      p: v(i.to_double(), 0, 0),
      rot: None,
      line: i,
      source: "s",
      normalized: false,
    }
    let x = { ..p, t: t + 2000000L, p: p.p.add(v(0.2, 0, 0)), }
    frames.push({
      t,
      y: sample_row(Some(p)),
      x: sample_row(if i == 5 { None } else { Some(x) }),
    })
  }
  let w = motion_window(frames, "A", 3000000L, 10000000L, true)
  assert_true(
    w.info
    is {
      "method": "resampled",
      "segments": 2,
      "first": 6,
      "last": 17,
      "grid_count": 11,
      "paired": 17,
      ..
    },
  )
  for i, p in w.planned {
    assert_true(p.sub(w.est[i]).norm() < 1.0e-10)
  }
  assert_true(
    motion_window(frames, "A", 3000000L, 10000000L, false).indices.is_empty(),
  )
}

///|
test "do not bridge missing time or extrapolate near the end of Int64" {
  let frames : Array[Frame] = []
  for i in [0L, 1L, 2L, 9L, 10L] {
    let t = @int64.MAX_VALUE - 10L + i
    let p : Pose = {
      t,
      p: v(0, 0, 0),
      rot: None,
      line: 1,
      source: "s",
      normalized: false,
    }
    frames.push({ t, y: sample_row(Some(p)), x: sample_row(Some(p)), })
  }
  let w = motion_window(frames, "A", 0L, 1L, true)
  assert_true(
    w.info is { "first": 0, "last": 2, "segments": 2, "grid_count": 3, .. },
  )
}
