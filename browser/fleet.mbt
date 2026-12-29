///|
// One accumulator per evaluation tick. Pose callbacks cover all members
// before the evaluator visits the configured, time-validated pairs.
priv struct FleetFrame {
  time : Int64
  points : Array[@e.V]
  mut sum : @e.V
  mut references : Int32
  mut valid : Int32
  mut distance : Double?
  mut pair : String
}

///|
fn fleet_frame(time : Int64) -> FleetFrame {
  {
    time,
    points: [],
    sum: @e.v(0, 0, 0),
    references: 0,
    valid: 0,
    distance: None,
    pair: "",
  }
}

///|
fn FleetFrame::pose(
  self : FleetFrame,
  target : @e.V?,
  measured : @e.V?,
) -> Unit {
  if target is Some(p) {
    self.sum = self.sum.add(p)
    self.references += 1
    self.points.push(p)
  }
  if measured is Some(p) {
    self.points.push(p)
  }
}

///|
// Use absolute spacing, not the error with respect to the reference.
// Missing or over-span pairs never reach this method. Keep the first tie.
fn FleetFrame::observe(
  self : FleetFrame,
  a : String,
  b : String,
  p : @e.V,
  q : @e.V,
) -> Unit {
  let d = p.sub(q).norm()
  self.valid += 1
  if self.distance is Some(old) && old <= d {
    return
  }
  self.distance = Some(d)
  self.pair = a + " ↔ " + b
}

///|
// Interpolate camera targets only. Interpolating the trajectories themselves
// would hide missing samples. Match the player's interpolation in frame space.
fn fleet_centers(frames : Array[FleetFrame], members : Int32) -> Array[@e.V] {
  let centers = Array::make(frames.length(), @e.v(0, 0, 0))
  let mut last = -1
  for i, f in frames {
    if f.references != members {
      continue
    }
    let p = f.sum.scale(1.0 / members.to_double())
    centers[i] = p
    for k in (last + 1)..<i {
      centers[k] = if last < 0 {
        p
      } else {
        let t = (i - k).to_double() / (i - last).to_double()
        p.add(centers[last].sub(p).scale(t))
      }
    }
    last = i
  }
  if last < 0 {
    // A partial log may have no complete reference frame. Use the earliest
    // available point, even when the initial frame was completely absent.
    for f in frames {
      if f.points.get(0) is Some(p) {
        centers.fill(p)
        break
      }
    }
  } else {
    for k in (last + 1)..<frames.length() {
      centers[k] = centers[last]
    }
  }
  centers
}

///|
// For any pitch, the two vertical screen limits are linear extrema of
// (horizontal radius, relative altitude). Only their convex hull can change
// the fit. Transfer its vertices instead of revisiting all poses on a drag.
fn camera_hull(points : Array[(Double, Double)]) -> Array[(Double, Double)] {
  if points.length() < 2 {
    return points
  }
  points.sort()
  let hull = []
  fn append(p : (Double, Double), start : Int32) -> Unit {
    while hull.length() >= start + 2 {
      let a : (Double, Double) = hull[hull.length() - 2]
      let b = hull[hull.length() - 1]
      let cross = (b.0 - a.0) * (p.1 - a.1) - (b.1 - a.1) * (p.0 - a.0)
      if cross > 0 {
        break
      }
      ignore(hull.pop())
    }
    hull.push(p)
  }
  for p in points {
    if hull.last() != Some(p) {
      append(p, 0)
    }
  }
  if hull.length() == 1 {
    return hull
  }
  let start = hull.length() - 1
  for i = points.length() - 2; i >= 0; i = i - 1 {
    let p = points[i]
    if hull.last() != Some(p) {
      append(p, start)
    }
  }
  ignore(hull.pop())
  hull
}

///|
fn fleet_projection(
  frames : Array[FleetFrame],
  members : Int32,
  pairs : Int32,
) -> Json {
  let centers = fleet_centers(frames, members)
  let envelope = []
  let mut radius = 0.05
  let mut low = None
  let mut closest = -1
  let nearest : Array[Json] = []
  for i, f in frames {
    for p in f.points {
      let delta = p.sub(centers[i])
      let r = @e.v(delta.x, delta.y, 0).norm()
      radius = radius.max(r)
      low = Some(delta.z.min(low.unwrap_or(delta.z)))
      envelope.push((r, delta.z))
    }
    let distance = match f.distance {
      Some(d) => {
        if closest < 0 || d < frames[closest].distance.unwrap() {
          closest = i
        }
        @json.to_json(d)
      }
      None => @json.null
    }
    nearest.push({ "d": distance, "pair": f.pair, "valid": f.valid })
  }
  {
    "closest": closest,
    "pairs": pairs,
    "nearest": Json::array(nearest),
    "camera": {
      "centers": @json.to_json(centers.map(p => [p.x, p.y, p.z])),
      "radius": radius,
      "low": low.unwrap_or(0.0),
      "envelope": @json.to_json(camera_hull(envelope)),
    },
  }
}
