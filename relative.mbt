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
  (position, rotation_rpe_deg(a, b, x, y))
}

///|
/// Principal rotation vector of R_ref^T R_est in the reference body frame.
/// At exactly 180 degrees the largest axis component is chosen positive.
pub fn rotation_vector_deg(reference : Pose, estimate : Pose) -> V? {
  guard reference.rot is Some(a) && estimate.rot is Some(b) else { return None }
  let r = mul(transpose(a), b)
  let w = v(r[2].y - r[1].z, r[0].z - r[2].x, r[1].x - r[0].y)
  let angle = angle_deg(r)
  if angle == 0.0 {
    return Some(v(0, 0, 0))
  }
  if angle < 179.9 {
    return Some(w.scale(angle / w.norm()))
  }
  // Near pi the skew nearly vanishes. Use the longest column of
  // R + R^T - 2 cos(theta) I and orient it from the skew.
  let twice_cos = r[0].x + r[1].y + r[2].z - 1.0
  let rt = transpose(r)
  let unit = eye()
  let mut axis = v(0, 0, 0)
  for i in 0..<3 {
    let candidate = r[i].add(rt[i]).sub(unit[i].scale(twice_cos))
    if candidate.norm() > axis.norm() {
      axis = candidate
    }
  }
  let signed = if axis.dot(w) < 0.0 { -angle } else { angle }
  Some(axis.scale(signed / axis.norm()))
}
