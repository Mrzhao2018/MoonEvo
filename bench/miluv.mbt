// This benchmark process only receives sanitized sensor measurements.
// Reference positions are prepared separately, after both estimates are written.

///|
#derive(FromJson)
priv struct RangeRecord {
  time : String
  a : Endpoint
  b : Endpoint
  distance : Double
}

///|
#derive(FromJson)
priv struct HeightTick {
  time : String
  heights : Array[Double]
}

///|
#derive(FromJson)
priv struct MiluvInput {
  ticks : Array[HeightTick]
  ranges : Array[RangeRecord]
}

///|
fn valid_offset(p : @e.V) -> Bool {
  p.x.is_finite() && p.y.is_finite() && p.z.is_finite()
}

///|
fn miluv(folder : String) -> Unit raise {
  let text = @fs.read_file_to_string(folder + "/observations.json")
  let data : MiluvInput = @json.from_json(
    @json.parse(text, reject_duplicate_keys=true),
  )
  let names = ["anchors", "cooperative"]
  let geometry_path = folder + "/geometry.csv"
  guard !@fs.path_exists(geometry_path) else { fail("existing UWB output") }
  let geometry = StringBuilder()
  geometry.write_string(
    "t_ns,robot_id,anchor_count,first_dt_ns,last_dt_ns,xy_min,vx,vy,yaw\n",
  )
  let output = names.map(fn(name) raise {
    guard !@fs.path_exists(folder + "/" + name + ".csv") else {
      fail("existing UWB output")
    }
    let buf = StringBuilder()
    buf.write_string("t_ns,robot_id,x,y,z\n")
    buf
  })
  let times : Array[Int64] = []
  for r in data.ranges {
    guard r.a.robot >= 0 &&
      r.a.robot < 3 &&
      r.b.robot >= -1 &&
      r.b.robot < 3 &&
      r.a.robot != r.b.robot &&
      valid_offset(r.a.offset) &&
      valid_offset(r.b.offset) &&
      r.distance > 0 &&
      r.distance.is_finite() else {
      fail("invalid UWB observation")
    }
    let t = @string.parse_int64(r.time, radix=10)
    guard t >= 0L && (times.is_empty() || times[times.length() - 1] <= t) else {
      fail("unordered UWB observations")
    }
    times.push(t)
  }
  guard !data.ticks.is_empty() else { fail("missing evaluation grid") }
  let mut previous = -1L
  let mut first = 0
  for tick in data.ticks {
    let t = @string.parse_int64(tick.time, radix=10)
    guard t > previous &&
      tick.heights.length() == 3 &&
      tick.heights.iter().all(h => h.is_finite()) else {
      fail("invalid height grid")
    }
    previous = t
    let links = []
    while first < times.length() && times[first] - t < -500000000L {
      first += 1
    }
    for j in first..<times.length() {
      let ns = times[j] - t
      if ns >= 500000000L {
        break
      }
      let r = data.ranges[j]
      links.push(Link::{
        a: r.a,
        b: r.b,
        dt: ns.to_double() / 1.0e9,
        distance: r.distance,
      })
    }
    let (individual, joint) = locate_window(links)
    for i in 0..<3 {
      let g = anchor_geometry(i, individual, links, times, first, t)
      let base = 5 * i
      geometry.write_string(
        "\{t},ifo00\{i+1},\{g.count},\{g.first_dt_ns},\{g.last_dt_ns},\{g.xy_min},\{individual[base+2]},\{individual[base+3]},\{individual[base+4]}\n",
      )
    }
    for k, state in [individual, joint] {
      for i, z in tick.heights {
        output[k].write_string(
          "\{t},ifo00\{i+1},\{state[5*i]},\{state[5*i+1]},\{z}\n",
        )
      }
    }
  }
  for k, name in names {
    @fs.write_string_to_file(
      folder + "/" + name + ".csv",
      output[k].to_string(),
    )
  }
  @fs.write_string_to_file(geometry_path, geometry.to_string())
}
