///|
#derive(ToJson)
pub(all) struct Nearest {
  a : String
  b : String
  distance : Double
  valid : Int32
}

// Same snapshot, same frame. Break exact ties by sorted robot IDs.

///|
pub fn closest_pair(points : Map[String, V]) -> Nearest? {
  let ids = points.keys().to_array()
  ids.sort()
  if ids.length() < 2 {
    return None
  }
  let mut best : Nearest? = None
  let mut count = 0
  for i, a in ids {
    for j in (i + 1)..<ids.length() {
      let b = ids[j]
      let d = points[a].sub(points[b]).norm()
      if !d.is_finite() {
        continue
      }
      count += 1
      if best is Some(old) && old.distance <= d {
        continue
      }
      best = Some({ a, b, distance: d, valid: 0, })
    }
  }
  best.map(p => { ..p, valid: count, })
}
