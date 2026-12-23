///|
pub fn Transform::pose(self : Transform, p : Pose) -> Pose {
  { ..p, p: self.apply(p.p), rot: p.rot.map(r => mul(self.r, r)), }
}
