///|
fn short(x : Double) -> String {
  if x.abs() > 100000.0 {
    return x.to_string()
  }
  ((x * 1000.0).round() / 1000.0).to_string()
}

///|
// Pixel coordinates have at most three fractional digits. Append them
// directly without allocating two decimal strings and a command per point.
fn pixel(out : StringBuilder, x : Double) -> Unit {
  if !(x >= 1.0 && x <= 999.0) {
    out.write_string(short(x))
    return
  }
  let k = (x * 1000.0).round().to_int()
  let digit = fn(d : Int32) {
    out.write_char((48 + d % 10).to_byte().to_char())
  }
  if k >= 100000 {
    digit(k / 100000)
  }
  if k >= 10000 {
    digit(k / 10000)
  }
  digit(k / 1000)
  if k % 1000 != 0 {
    out.write_char('.')
    digit(k / 100)
    if k % 100 != 0 {
      digit(k / 10)
    }
    if k % 10 != 0 {
      digit(k)
    }
  }
}

///|
fn esc(s : String) -> String {
  s
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
}

///|
fn panel(
  o : StringBuilder,
  r : Report,
  col : Int32,
  title : String,
  subtitle : String,
  keys : Array[String],
  equal : Bool,
) -> Unit {
  let mut x0 = 1.0e300
  let mut x1 = -1.0e300
  let mut y0 = if equal { 1.0e300 } else { 0.0 }
  let mut y1 = -1.0e300
  for key in keys {
    for item in r.plots.get_or_default(key, []) {
      if item is Some((x, y)) {
        if x < x0 {
          x0 = x
        }
        if x > x1 {
          x1 = x
        }
        if y < y0 {
          y0 = y
        }
        if y > y1 {
          y1 = y
        }
      }
    }
  }
  o.write_string(
    "<g transform='translate(\{30+col*388},126)'><rect width='368' height='384' rx='12' fill='white'/><text x='22' y='36' font-weight='bold' font-size='19'>\{esc(title)}</text><text x='22' y='61' fill='#506276'>\{esc(subtitle)}</text>",
  )
  if x0 > x1 {
    o.write_string("<text x='24' y='180'>No valid samples</text></g>")
    return
  }
  if x1 - x0 < 1.0e-9 {
    x0 -= 0.5
    x1 += 0.5
  }
  if y1 - y0 < 1.0e-9 {
    y0 -= 0.5
    y1 += 0.5
  }
  if equal {
    let d = (x1 - x0 - (y1 - y0)) / 2.0
    if d > 0.0 {
      y0 -= d
      y1 += d
    } else {
      x0 += d
      x1 -= d
    }
  }
  for i in 0..<5 {
    let x = 62 + i * 62
    let y = 94 + i * 62
    o.write_string("<path stroke='#e3e9ee' d='M\{x} 94v248 M62 \{y}h248'/>")
    if i % 2 == 0 {
      let k = i.to_double() / 4.0
      o.write_string(
        "<text text-anchor='end' x='55' y='\{y+4}'>\{short(y1-k*(y1-y0))}</text><text text-anchor='middle' x='\{x}' y='364'>\{short(x0+k*(x1-x0))}</text>",
      )
    }
  }
  for i, key in keys {
    let color = if key.has_prefix("ref:") {
      "#26384c"
    } else {
      ["#0c827c", "#e06030", "#0c827c", "#e06030"][i % 4]
    }
    let dash = if key.has_prefix("ref:") ||
      key == "plan" ||
      key == "target_volume" ||
      key == "spacing_ref" {
      "stroke-dasharray='6 5'"
    } else {
      ""
    }
    let mut pen = false
    let dots = key == "flag" || key == "repeat"
    if !dots {
      o.write_string("<path d='")
    }
    for item in r.plots.get_or_default(key, []) {
      if item is Some((x, y)) {
        let px = 62.0 + 248.0 * (x - x0) / (x1 - x0)
        let py = 342.0 - 248.0 * (y - y0) / (y1 - y0)
        if dots {
          o.write_string(
            "<circle cx='\{short(px)}' cy='\{short(py)}' r='2.5' fill='\{color}'/>",
          )
        } else {
          o.write_char(if pen { 'L' } else { 'M' })
          pixel(o, px)
          o.write_char(' ')
          pixel(o, py)
          pen = true
        }
      } else {
        pen = false
      }
    }
    if dots {
      o.write_string("<path d='")
    }
    o.write_string(
      "' stroke='\{color}' \{dash} stroke-width='2.2' fill='none'/>",
    )
  }
  o.write_string("</g>")
}

///|
pub fn overview(r : Report, cfg : Config) -> String {
  let o = StringBuilder()
  let (start, end) = r.plots["window"][0].unwrap()
  let flight = cfg.trace != ""
  let key = if flight {
    "raw:7"
  } else if !cfg.leaders.is_empty() {
    "actual_rank:team"
  } else {
    "raw:team"
  }
  let s = r.metrics.get_or_default(key, r.metrics["raw:" + cfg.anchor])
  o.write_string(
    "<svg xmlns='http://www.w3.org/2000/svg' width='1200' height='570' viewBox='0 0 1200 570'><rect width='1200' height='570' fill='#eff3f6'/><g font-family='Arial,sans-serif' font-size='13' fill='#142f43'><text x='32' y='48' font-size='29' font-weight='bold'>MoonEvo   /   Trajectory review</text><text x='34' y='84'>\{short(start)} to \{short(end)} s     |     Alignment: \{esc(cfg.alignment)}     |     \{esc(key)} coverage: \{s.valid} / \{s.total}</text>",
  )
  let mut caption = "Horizontal axis: mission time (s). Gaps indicate unavailable data."
  if flight {
    panel(
      o,
      r,
      0,
      "CF7 tracking",
      "3D error (m) / orange: fallback",
      ["raw:7", "flag", "repeat"],
      false,
    )
    panel(
      o,
      r,
      1,
      "Follower holdout",
      "CF9 teal / CF10 orange (m)",
      ["holdout:9", "holdout:10"],
      false,
    )
    panel(
      o,
      r,
      2,
      "Leader volume ratio",
      "Target dashed / actual solid",
      ["actual_volume", "target_volume"],
      false,
    )
    caption = "Time (s)   |   CF7 baseline dots: repeated position   |   Reconstructed plan vs onboard estimates. No independent ground truth."
  } else if !cfg.leaders.is_empty() {
    let names = cfg.template
      .keys()
      .filter(id => r.plots.contains("holdout:" + id))
      .to_array()
    let id = if r.plots.contains("holdout:9") {
      "9"
    } else if !names.is_empty() {
      names[0]
    } else {
      cfg.anchor
    }
    panel(
      o,
      r,
      0,
      "Holdout / " + id,
      "Residual (m) over time (s)",
      ["holdout:" + id],
      false,
    )
    panel(
      o,
      r,
      1,
      "Volume ratio",
      "Actual & target over time (s)",
      ["actual_volume", "target_volume"],
      false,
    )
    panel(
      o,
      r,
      2,
      "Minimum volume",
      "Oblique projection (m)",
      ["measured", "plan"],
      true,
    )
    caption = "Teal: measured   /   Orange dashed: target   |   Projection axes: x - 0.45 y and z + 0.25 y (m)."
  } else if r.plots.contains("individual:A") &&
    r.plots.contains("shared:B") &&
    r.metrics.contains("distance_abs:A|B") {
    for i, mode in ["individual", "shared"] {
      let m = r.metrics[mode + ":team"]
      let label = match m.rmse {
        Some(x) => "RMSE \{short(x)} m"
        None => "degenerate"
      }
      panel(
        o,
        r,
        i,
        if i == 0 {
          "Individual SE(3)"
        } else {
          "Shared SE(3)"
        },
        label + " / XY (m)",
        [mode + ":A", mode + ":B", "ref:A", "ref:B"],
        true,
      )
    }
    let mean = fn(key : String) {
      let vals = r.plots[key].filter_map(x => x.map(p => p.1))
      if vals.is_empty() {
        "n/a"
      } else {
        let x = vals.fold(init=0.0, fn(a, b) { a + b }) /
          vals.length().to_double()
        if short(x) == "1" {
          "1.0"
        } else {
          short(x)
        }
      }
    }
    let ref_avg = mean("spacing_ref")
    let est_avg = mean("spacing_est")
    panel(
      o,
      r,
      2,
      "Separation",
      "Ref \{ref_avg} m / est \{est_avg} m",
      ["spacing_est", "spacing_ref"],
      false,
    )
    caption = "XY: A teal / B orange   |   Dashed: reference   /   Solid: estimate   |   Right: separation (m) over time (s)."
  } else {
    let id = cfg.anchor
    panel(o, r, 0, "Raw / " + id, "Position error (m)", ["raw:" + id], false)
    panel(o, r, 1, "Reference", "XY (m)", ["ref:" + id], true)
    panel(
      o,
      r,
      2,
      "First pair",
      "Distance (m)",
      ["spacing_est", "spacing_ref"],
      false,
    )
  }
  o.write_string("<text x='34' y='546'>\{caption}</text></g></svg>")
  o.to_string()
}
