///|
#derive(FromJson, ToJson)
priv struct TrackJob {
  reference : @e.Input
  estimates : Array[@e.Input]
  alignment : String
  tolerance_ns : String
  step : Int32
  fit_ns : Array[String]
  eval_ns : Array[String]
}

///|
fn track_job(file : String, dest : String, bound : Int64?) -> Unit raise {
  let root = dest.replace_all(old="\\", new="/")
  if root == "" ||
    (
      @fs.path_exists(root) &&
      (!@fs.is_dir(root) || !@fs.read_dir(root).is_empty())
    ) {
    fail("output must be empty")
  }
  let path = file.replace_all(old="\\", new="/")
  let base = match path.rev_split_once("/") {
    Some((dir, _)) => dir.to_owned() + "/"
    None => ""
  }
  let text = read(path)
  let cfg : TrackJob = @json.from_json(
    @json.parse(
      if text.has_prefix("\u{FEFF}") {
        text[1:].to_owned()
      } else {
        text
      },
      reject_duplicate_keys=true,
    ),
  )
  let one = fn(input : @e.Input) raise {
    guard input.clock != "" &&
      input.clock == cfg.reference.clock &&
      input.frame != "" &&
      (cfg.alignment != "none" || input.frame == cfg.reference.frame) &&
      (input.format == "kitti") == (cfg.reference.format == "kitti") &&
      input.path != "" &&
      !input.path.has_prefix("/") &&
      !input.path.has_prefix("\\") &&
      !input.path.contains(":") else {
      fail("check clocks, frames, KITTI formats and relative paths")
    }
    let rows = load(base, [input])
    guard rows.length() == 1 && rows.get(input.id) is Some(track) else {
      fail("expected one trajectory with the declared id in " + input.path)
    }
    track
  }
  let reference = one(cfg.reference)
  let estimates = []
  for entry in cfg.estimates {
    estimates.push((entry.source, one(entry)))
  }
  let report = @e.compare_tracks(
    reference,
    estimates,
    alignment=cfg.alignment,
    step=cfg.step,
    tolerance_ns=@e.ns(cfg.tolerance_ns),
    fit_ns=cfg.fit_ns,
    eval_ns=cfg.eval_ns,
    interpolate_ns?=bound,
  )
  guard report is Object(obj) && obj.get("metrics") is Some(Object(metrics)) else {
    fail("missing metrics")
  }
  obj["config"] = @json.to_json(cfg)
  let csv = StringBuilder()
  csv.write_string(
    "algorithm_index,label,metric,unit,total,valid,coverage,available_rmse,common_count,common_rmse\n",
  )
  let field = fn(j : Json) { if j is Null { "" } else { j.stringify() } }
  for key, metric in metrics {
    guard metric is { "unit": String(unit), "runs": Array(runs), .. } else {
      fail("bad metric")
    }
    for i, row in runs {
      guard row
        is {
          "available": { "total": total, "valid": valid, "rmse": own, .. },
          "coverage": coverage,
          "common": { "valid": count, "rmse": common, .. },
          ..
        } else {
        fail("bad score")
      }
      let label = cfg.estimates[i].source
      let safe = if ["=", "+", "-", "@"]
        .iter()
        .any(s => label.trim().has_prefix(s)) {
        "'" + label
      } else {
        label
      }
      csv.write_string(
        [
          i.to_string(),
          "\"" + safe.replace_all(old="\"", new="\"\"") + "\"",
          key,
          unit,
          field(total),
          field(valid),
          field(coverage),
          field(own),
          field(count),
          field(common),
        ].join(",") +
        "\n",
      )
    }
  }
  create(root)
  save(root + "/tracks.json", report.stringify())
  save(root + "/scores.csv", csv.to_string())
  for i, entry in cfg.estimates {
    println("\{i}  \{entry.source}")
  }
  println(csv.to_string())
}
