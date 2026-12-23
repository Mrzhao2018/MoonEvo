///|
/// Vector from observer to target expressed in the observer's body frame.
pub fn body_vector(observer : Pose, target : Pose) -> V? {
  observer.rot.map(r => inverse_rotate(r, target.p.sub(observer.p)))
}

///|
fn angle_deg(r : Array[V]) -> Double {
  // Both arguments are doubled. atan2 stays accurate near zero and pi.
  let skew = v(r[2].y - r[1].z, r[0].z - r[2].x, r[1].x - r[0].y)
  @math.atan2(skew.norm(), r[0].x + r[1].y + r[2].z - 1.0) *
  (180.0 / 3.141592653589793)
}

///|
/// Same-time directed A -> B errors in metres and degrees, respectively.
pub fn relative_errors(
  a : Pose,
  b : Pose,
  x : Pose,
  y : Pose,
) -> (Double?, Double?) {
  let position = match (body_vector(a, b), body_vector(x, y)) {
    (Some(u), Some(w)) => Some(u.sub(w).norm())
    _ => None
  }
  let angle = match (a.rot, b.rot, x.rot, y.rot) {
    (Some(ra), Some(rb), Some(rx), Some(ry)) => {
      let reference = mul(transpose(ra), rb)
      let estimate = mul(transpose(rx), ry)
      Some(angle_deg(mul(transpose(reference), estimate)))
    }
    _ => None
  }
  (position, angle)
}
