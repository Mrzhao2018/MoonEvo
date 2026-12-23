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
