///|
fn xyz(p : @e.V) -> Array[Double] {
  [p.x, p.y, p.z]
}

///|
fn studio(
  report : @e.Report,
  reference : Map[String, Array[@e.Pose]],
  poses : Map[String, Array[@e.Pose]],
) -> String {
  let data : Map[String, Json] = Map([])
  data["ids"] = @json.to_json(["A", "B"])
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
