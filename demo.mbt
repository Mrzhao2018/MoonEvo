///|
pub fn pair(estimated : Bool) -> String {
  let out = StringBuilder()
  out.write_string("t_ns,robot_id,x,y,z,qx,qy,qz,qw\n")
  for i in 0..<201 {
    let t = i.to_double() * 0.05
    for id in ["A", "B"] {
      let d = (if estimated { 0.6 } else { 0.5 }) *
        (if id == "A" { -1.0 } else { 1.0 })
      out.write_string(
        "\{i.to_int64()*50000000L},\{id},\{@math.sin(t)+d},\{@math.cos(t)},\{0.2*@math.sin(2.0*t)},0,0,0,1\n",
      )
    }
  }
  out.to_string()
}

///|
/// Keep range fixed while robot B moves from forward to left of A.
pub fn direction(estimated : Bool) -> String {
  let out = StringBuilder()
  out.write_string("t_ns,robot_id,x,y,z,qx,qy,qz,qw\n")
  for i in 0..<201 {
    let t = i.to_double() * 0.05
    let s = if !estimated || i <= 40 {
      0.0
    } else if i >= 120 {
      1.0
    } else {
      (t - 2.0) / 4.0
    }
    let angle = s * 1.5707963267948966
    let x = 0.35 * @math.sin(t)
    let y = 0.35 * @math.cos(t)
    let ns = i.to_int64() * 50000000L
    out.write_string("\{ns},A,\{x},\{y},0,0,0,0,1\n")
    out.write_string(
      "\{ns},B,\{x+@math.cos(angle)},\{y+@math.sin(angle)},0,0,0,\{@math.sin(angle/2)},\{@math.cos(angle/2)}\n",
    )
  }
  out.to_string()
}
