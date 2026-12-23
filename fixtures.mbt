///|
pub fn input(path : String, source : String) -> Input {
  {
    path,
    source,
    id: "",
    format: "csv",
    offset_ns: "0",
    clock: "mission",
    frame: "world",
  }
}

///|
pub fn example(name : String) -> Config {
  if name == "timing" {
    return {
      ..example("pair"),
      alignment: "none",
      tolerance_ns: "12000000",
      max_span_ns: "12000000",
      reference: [input("reference.csv", "synthetic_timing")],
      estimate: [input("estimate.csv", "synthetic_timing")],
    }
  }
  let pair = name == "pair" || name == "direction"
  let template : Map[String, V] = if pair {
    Map([])
  } else {
    {
      "1": v(0, 0, 0),
      "4": v(1, 0, 0),
      "7": v(0, 1, 0),
      "8": v(0, 0, 1),
      "2": v(0.5, 0, 0),
      "3": v(0, 0.5, 0),
      "5": v(0.5, 0.5, 0),
      "6": v(0, 0, 0.5),
      "9": v(0.5, 0, 0.5),
      "10": v(0, 0.5, 0.5),
    }
  }
  {
    reference: [input("reference.csv", "synthetic")],
    estimate: [input("estimate.csv", "synthetic")],
    anchor: if pair {
      "A"
    } else {
      "1"
    },
    tolerance_ns: "0",
    max_span_ns: "0",
    alignment: if pair {
      "all"
    } else {
      "none"
    },
    step: 1,
    fit_ns: [],
    eval_ns: [],
    leaders: if pair {
      []
    } else {
      ["1", "4", "7", "8"]
    },
    template,
    pairs: [],
    max_condition: 1.0e8,
    trace: "",
    checks: "",
  }
}

///|
/// Lane change with asynchronous observation timestamps and a missing block.
/// Only the lateral motion is delayed. The clocks use the same time origin.
pub fn timing(estimated : Bool) -> String {
  let out = StringBuilder()
  out.write_string("t_ns,robot_id,x,y,z\n")
  let jitter = [0, 2, 2, 0, 0]
  let skew = [6, 7, 8, 9, 8]
  for i in 0..<240 {
    if estimated && i >= 180 && i < 190 {
      continue
    }
    let ms = i * 50 + jitter[i % 5] + (if estimated { skew[i % 5] } else { 0 })
    let x = ms.to_double() * 0.0006
    let y = 3.0 * ease(if estimated { ms - 400 } else { ms }, 3000, 6000)
    out.write_string("\{ms.to_int64()*1000000L},A,\{x},\{y},0\n")
  }
  out.to_string()
}

///|
/// Synthetic corridor pass at 20 Hz. Robot 9 follows the same lateral
/// contraction profile 24 ticks late, then expands on schedule.
pub fn corridor(delayed : Bool) -> String {
  let out = StringBuilder()
  out.write_string("t_ns,robot_id,x,y,z\n")
  let q = example("tetra").template
  for i in 0..<400 {
    for id, p in q {
      let tick = if delayed && id == "9" { i - 24 } else { i }
      let half = 2.0 - 1.2 * (ease(tick, 40, 120) - ease(i, 280, 360))
      let x = 0.75 * (i.to_double() * 0.05 - 10.0) + 1.5 - 3.0 * (p.y + p.z)
      let y = half * (1.0 - 2.0 * (p.x + p.z))
      let z = 2.75 - 1.5 * (p.x + p.y)
      out.write_string("\{i.to_int64()*50000000L},\{id},\{x},\{y},\{z}\n")
    }
  }
  out.to_string()
}

// Five consecutive 80-frame windows at 20 Hz. The disturbance lasts [5,7).

///|
fn ease(i : Int32, start : Int32, end : Int32) -> Double {
  if i <= start {
    return 0.0
  }
  if i >= end {
    return 1.0
  }
  let u = (i - start).to_double() / (end - start).to_double()
  u * u * u * (10.0 + u * (6.0 * u - 15.0))
}

///|
pub fn tetra(
  estimated : Bool,
  count~ : Int32 = 400,
  smooth~ : Bool = false,
) -> String {
  let out = StringBuilder()
  out.write_string("t_ns,robot_id,x,y,z\n")
  let q = example("tetra").template
  for i in 0..<count {
    let t = i.to_double() * 0.05
    let a = @math.cos(0.4 * t)
    let b = @math.sin(0.4 * t)
    for id, point in q {
      if estimated && id == "4" && i >= 340 && i < 360 {
        continue
      }
      let x = point.x * (1.0 + 0.2 * @math.sin(t)) +
        0.15 * point.y * @math.cos(t)
      let y = point.y * (1.0 + 0.1 * @math.cos(t))
      let z = point.z + 0.3
      let h = if estimated && smooth {
        // Ease the synthetic motion itself so samples, charts and replay agree.
        let single = if id == "9" {
          ease(i, 88, 100) - ease(i, 128, 140)
        } else {
          0.0
        }
        let lift = ease(i, 148, 160) - ease(i, 220, 240)
        let flat = ease(i, 220, 240) - ease(i, 300, 320)
        if flat == 1.0 {
          0.3
        } else {
          z + 0.12 * (single + lift) - point.z * flat
        }
      } else if estimated && i >= 240 && i < 320 {
        0.3
      } else if estimated &&
        ((i >= 100 && i < 140 && id == "9") || (i >= 160 && i < 240)) {
        z + 0.12
      } else {
        z
      }
      out.write_string(
        "\{i.to_int64()*50000000L},\{id},\{a*x-b*y+0.1*t},\{b*x+a*y},\{h}\n",
      )
    }
  }
  out.to_string()
}

///|
pub fn assert_demo(name : String, r : Report) -> Unit raise {
  let m = r.metrics
  let close = fn(key : String, x : Double) raise {
    guard m.get(key) is Some(s) && s.rmse is Some(y) && (x - y).abs() < 1.0e-8 else {
      fail("unexpected \{key}")
    }
  }
  if name == "pair" {
    close("individual:team", 0)
    close("shared:team", 0.1)
    close("distance_abs:A|B", 0.2)
    close("rpe:A", 0)
    close("rpe:B", 0)
  } else {
    for id in ["2", "3", "5", "6", "9", "10"] {
      let k = "holdout:" + id
      if m[k].valid != 380 {
        fail("bad coverage")
      }
      close(k, if id == "9" { 0.12 * (40.0 / 380.0).sqrt() } else { 0 })
    }
    for i in 0..<400 {
      let point = r.plots["holdout:9"][i]
      if i >= 340 && i < 360 {
        if point is Some(_) {
          fail("expected gap")
        }
        continue
      }
      let expected = if i >= 100 && i < 140 { 0.12 } else { 0.0 }
      guard point is Some((_, d)) && (d - expected).abs() < 1.0e-8 else {
        fail("holdout timing")
      }
      if i >= 240 && i < 320 {
        guard r.plots["actual_volume"][i] is Some((_, a)) &&
          a < 1.0e-8 &&
          r.plots["target_volume"][i] is Some((_, b)) &&
          b > 0.5 else {
          fail("flattening")
        }
      }
    }
    if m["actual_condition:team"].valid != 300 || m["distance:1|7"].valid != 400 {
      fail("bad shape or pair coverage")
    }
  }
}
