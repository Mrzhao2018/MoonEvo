///|
fn xyz(p : @e.V) -> Array[Double] {
  [p.x, p.y, p.z]
}

///|
fn studio(
  report : @e.Report,
  reference : Map[String, Array[@e.Pose]],
  poses : Map[String, Array[@e.Pose]],
  direction : Bool,
) -> String {
  let data : Map[String, Json] = Map([])
  data["ids"] = @json.to_json(["A", "B"])
  data["direction"] = @json.to_json(direction)
  for (a, b) in [("A", "B"), ("B", "A")] {
    let pairs : Array[Json] = []
    for i, x in poses[a] {
      let y = poses[b][i]
      let r = reference[a][i]
      let s = reference[b][i]
      let (position, angle) = @e.relative_errors(r, s, x, y)
      pairs.push({
        "target": @json.to_json(xyz(@e.body_vector(r, s).unwrap())),
        "actual": @json.to_json(xyz(@e.body_vector(x, y).unwrap())),
        "position": position.unwrap(),
        "angle": angle.unwrap(),
      })
    }
    data[a + "|" + b] = @json.to_json(pairs)
  }
  for id in ["A", "B"] {
    data["raw" + id] = @json.to_json(poses[id].map(p => xyz(p.p)))
    data["ref" + id] = @json.to_json(reference[id].map(p => xyz(p.p)))
    for mode in ["individual", "shared"] {
      let k = if mode == "shared" { "shared" } else { "individual:" + id }
      let tf = report.transforms[k].unwrap()
      data[mode + id] = @json.to_json(poses[id].map(p => xyz(tf.apply(p.p))))
    }
  }
  let rows = []
  for i, p in poses["A"] {
    rows.push([p.line, poses["B"][i].line])
  }
  data["rows"] = @json.to_json(rows)
  let scores : Map[String, Double] = Map([])
  for mode in ["raw", "individual", "shared"] {
    scores[mode] = report.metrics[mode + ":team"].rmse.unwrap()
  }
  data["rmse"] = @json.to_json(scores)
  data["time"] = @json.to_json(
    report.plots["spacing_est"].map(p => p.unwrap().0),
  )
  data["measured"] = @json.to_json(
    report.plots["spacing_est"].map(p => p.unwrap().1),
  )
  data["target"] = @json.to_json(
    report.plots["spacing_ref"].map(p => p.unwrap().1),
  )
  render_page(@json.to_json(data))
}

// Join on the same exact anchor ticks as the zero-tolerance built-in scenarios.

///|
fn fleet_page(
  cfg : @e.Config,
  refs : Map[String, Array[@e.Pose]],
  measured : Map[String, Array[@e.Pose]],
  trace : @e.Trace,
  result : @e.Report,
) -> String raise {
  let ids = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "10"]
  let axis = refs[cfg.anchor].map(p => p.t)
  let data : Map[String, Json] = Map([])
  for id in ids {
    for m in ["raw", "holdout"] {
      let key = m + ":" + id
      if result.plots.get(key) is Some(points) {
        data[key] = @json.to_json(
          points.map(item => {
            match item {
              Some((_, x)) => @json.to_json(x)
              None => @json.null
            }
          }),
        )
      }
    }
  }
  for
    key in [
      "actual_rank", "target_rank", "actual_volume", "target_volume", "actual_sigma3",
    ] {
    data[key] = @json.to_json(
      result.plots[key].map(item => {
        match item {
          Some((_, x)) => @json.to_json(x)
          None => @json.null
        }
      }),
    )
  }
  data["leaders"] = @json.to_json(cfg.leaders)
  data["ids"] = @json.to_json(ids)
  data["time"] = @json.to_json(axis.map(t => t.to_double() / 1.0e9))
  data["flight"] = @json.to_json(!trace.lines.is_empty())
  data["original"] = @json.to_json(
    axis.map(t => trace.lines.get_or_default(t, 0)),
  )
  let frames : Array[Map[String, @e.V]] = axis.map(_ => Map([]))
  let rows : Array[Array[Json]] = axis.map(_ => [])
  for id in ids {
    guard refs.get(id) is Some(r) && measured.get(id) is Some(m) else {
      fail("unknown fleet")
    }
    let samples = @e.associate(axis, m, 0L).poses
    let targets = @e.associate(axis, r, 0L).poses
    let x : Array[Json] = []
    let y : Array[Json] = []
    for i, p in samples {
      guard targets[i] is Some(q) else { fail("missing target") }
      y.push(@json.to_json(xyz(q.p)))
      match p {
        Some(a) => {
          frames[i][id] = a.p
          rows[i].push(@json.to_json(a.line))
          x.push(@json.to_json(xyz(a.p)))
        }
        None => {
          rows[i].push(@json.null)
          x.push(@json.null)
        }
      }
    }
    data["raw" + id] = @json.to_json(x)
    data["ref" + id] = @json.to_json(y)
  }
  let nearest : Array[Json] = []
  for points in frames {
    guard @e.closest_pair(points) is Some(n) else {
      fail("fewer than two measured poses")
    }
    nearest.push(@json.to_json(n))
  }
  data["nearest"] = @json.to_json(nearest)
  data["rows"] = @json.to_json(rows)
  render_page(@json.to_json(data))
}
