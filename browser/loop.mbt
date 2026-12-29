///|
// One 24 s circuit at 20 Hz, including the closing sample. Both Studio
// views share the path, timestamp grid and local disturbance envelope.
priv struct LoopFrame {
  reference : @e.Pose
  phase : Double
  yaw : Double
  bump : Double
}

///|
// Active Z-Y-X rotation. Build typed poses without a TUM text round trip.
fn loop_rotation(yaw : Double, pitch : Double, roll : Double) -> Array[@e.V] {
  let c = @math.cos(yaw)
  let s = @math.sin(yaw)
  let cp = @math.cos(pitch)
  let sp = @math.sin(pitch)
  let cr = @math.cos(roll)
  let sr = @math.sin(roll)
  [
    @e.v(c * cp, c * sp * sr - s * cr, c * sp * cr + s * sr),
    @e.v(s * cp, s * sp * sr + c * cr, s * sp * cr - c * sr),
    @e.v(-sp, cp * sr, cp * cr),
  ]
}

///|
fn loop_frame(i : Int32) -> LoopFrame {
  let t = i.to_double() / 20.0
  let phase = t * @math.PI / 12.0
  let wave = @math.sin(2.0 * phase)
  let x = 5.0 * @math.cos(phase)
  let y = 3.0 * @math.sin(phase) + 0.75 * wave
  let yaw = @math.atan2(
    3.0 * @math.cos(phase) + 1.5 * @math.cos(2.0 * phase),
    -5.0 * @math.sin(phase),
  )
  let bump = if t > 12.0 && t < 18.0 {
    let d = @math.sin((t - 12.0) * @math.PI / 6.0)
    d * d
  } else {
    0.0
  }
  let reference : @e.Pose = {
    t: i.to_int64() * 50000000L,
    p: @e.v(x, y, 0.8 * wave),
    rot: Some(loop_rotation(yaw, 0.0, 0.0)),
    line: i + 1,
    source: "reference.csv",
    normalized: false,
  }
  { reference, phase, yaw, bump, }
}

///|
// A fixed scale, yaw and translation can be removed by Sim(3). The
// additional position and attitude errors only occur between 12 and 18 s.
fn loop_slam() -> (Map[String, Array[@e.Pose]], Map[String, Array[@e.Pose]]) {
  let truth = []
  let estimate : Array[@e.Pose] = []
  let angle = 0.42
  let c = @math.cos(angle)
  let s = @math.sin(angle)
  for i in 0..<=480 {
    let { reference, phase, yaw, bump, } = loop_frame(i)
    truth.push(reference)
    let x = reference.p.x - 0.55 * bump
    let y = reference.p.y - 1.1 * bump
    let z = reference.p.z + 0.43 * bump
    let p = @e.v(
      1.25 * (c * x - s * y) + 1.9,
      1.25 * (s * x + c * y) - 1.0,
      1.25 * z + 0.55,
    )
    let orientation = loop_rotation(
      yaw + angle + 0.18 * bump,
      -0.1 * bump,
      0.08 * bump * @math.sin(phase * 4.0),
    )
    estimate.push({
      ..reference,
      p,
      rot: Some(orientation),
      source: "estimate.csv",
    })
  }
  ({ "A": truth }, { "A": estimate })
}

///|
// Algorithm B loses 45 frames near the largest disturbance. Its timestamps
// retain the original grid, while line numbers follow the shorter track.
fn loop_comparison() -> (Array[@e.Pose], Array[(String, Array[@e.Pose])]) {
  let truth = []
  let continuous : Array[@e.Pose] = []
  let partial : Array[@e.Pose] = []
  for i in 0..<=480 {
    let { reference, bump, .. } = loop_frame(i)
    truth.push(reference)
    let drift = fn(gain : Double, slip : Double) {
      let d = slip * bump
      reference.p.scale(gain).add(@e.v(d, -d, 0.0))
    }
    continuous.push({ ..reference, p: drift(1.03, 0.42), source: "estimate-0", })
    if i < 278 || i > 322 {
      partial.push({
        ..reference,
        p: drift(1.12, 0.05),
        line: partial.length() + 1,
        source: "estimate-1",
      })
    }
  }
  (truth, [("A · 连续跟踪", continuous), ("B · 局部缺测", partial)])
}
