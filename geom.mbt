///|
#valtype
#derive(ToJson, FromJson, Eq)
pub(all) struct V {
  x : Double
  y : Double
  z : Double
}

///|
pub fn v(x : Double, y : Double, z : Double) -> V {
  { x, y, z, }
}

///|
pub fn V::add(a : V, b : V) -> V {
  v(a.x + b.x, a.y + b.y, a.z + b.z)
}

///|
pub fn V::sub(a : V, b : V) -> V {
  v(a.x - b.x, a.y - b.y, a.z - b.z)
}

///|
pub fn V::scale(a : V, k : Double) -> V {
  v(a.x * k, a.y * k, a.z * k)
}

///|
pub fn V::dot(a : V, b : V) -> Double {
  a.x * b.x + a.y * b.y + a.z * b.z
}

///|
fn V::cross(a : V, b : V) -> V {
  v(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}

///|
pub fn V::norm(a : V) -> Double {
  let square = a.dot(a)
  if square.is_finite() && square >= 1.0e-300 {
    return square.sqrt()
  }
  let mut scale = a.x.abs()
  if a.y.abs() > scale {
    scale = a.y.abs()
  }
  if a.z.abs() > scale {
    scale = a.z.abs()
  }
  if scale == 0 || !scale.is_finite() {
    return square.sqrt()
  }
  let b = v(a.x / scale, a.y / scale, a.z / scale)
  scale * b.dot(b).sqrt()
}

///|
pub fn distance_error(a : V, b : V, c : V, d : V) -> Double {
  a.sub(b).norm() - c.sub(d).norm()
}
