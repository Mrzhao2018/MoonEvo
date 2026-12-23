///|
/// Positive uniform scale followed by a proper rigid transform.
/// Scale applies only to translation, never to orientation.
pub struct Similarity {
  scale : Double
  rigid : Transform
}

///|
pub fn Similarity::apply(self : Similarity, p : V) -> V {
  self.rigid.apply(p.scale(self.scale))
}

///|
pub fn Similarity::pose(self : Similarity, p : Pose) -> Pose {
  self.rigid.pose({ ..p, p: p.p.scale(self.scale), })
}

///|
/// Least-squares estimate-to-reference Sim(3) on paired positions.
/// Like fit, returns None when the rotation is underdetermined.
pub fn fit_similarity(x : Array[V], y : Array[V]) -> Similarity? raise {
  guard fit(x, y) is Some(tf) else { return None }
  let a = center_offset(x)
  let b = center_offset(y)
  let mut cross = 0.0
  let mut energy = 0.0
  let mut dc = 0.0
  let mut de = 0.0
  for i, p in x {
    let u = p.sub(x[0]).sub(a)
    let w = y[i].sub(y[0]).sub(b)
    let c = mv(tf.r, u).dot(w) - dc
    let e = u.dot(u) - de
    let next = cross + c
    let total = energy + e
    dc = next - cross - c
    de = total - energy - e
    cross = next
    energy = total
  }
  let scale = cross / energy
  guard scale.is_finite() && scale > 0.0 else {
    fail("invalid similarity scale")
  }
  let t = y[0]
    .sub(mv(tf.r, x[0].scale(scale)))
    .add(b.sub(mv(tf.r, a.scale(scale))))
  guard t.x.is_finite() && t.y.is_finite() && t.z.is_finite() else {
    fail("invalid similarity translation")
  }
  Some({ scale, rigid: { ..tf, t, }, })
}

///|
/// Unsigned geodesic angle in degrees for a pair of oriented poses.
pub fn rotation_error_deg(reference : Pose, estimate : Pose) -> Double? {
  match (reference.rot, estimate.rot) {
    (Some(a), Some(b)) => Some(angle_deg(mul(transpose(a), b)))
    _ => None
  }
}

///|
/// Rotation component of RPE for the same interval as rpe.
pub fn rotation_rpe_deg(a : Pose, b : Pose, c : Pose, d : Pose) -> Double? {
  match (a.rot, b.rot, c.rot, d.rot) {
    (Some(ra), Some(rb), Some(rc), Some(rd)) => {
      let reference = mul(transpose(ra), rb)
      let estimate = mul(transpose(rc), rd)
      Some(angle_deg(mul(transpose(reference), estimate)))
    }
    _ => None
  }
}
