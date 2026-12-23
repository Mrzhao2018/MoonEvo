///|
/// Read a validated input group, applying offsets and rejecting duplicate IDs.
pub fn load_sources(
  group : Array[Input],
  read : (String) -> String raise,
) -> Map[String, Array[Pose]] raise {
  load_group(group, fn(g, id, offset) raise {
    if g.format == "kitti" || g.format == "euroc" {
      dataset(read(g.path), g, offset)
    } else {
      parse(read(g.path), g.path, tum_id=id, offset~)
    }
  })
}

///|
/// Load UTF-8 files using the same group validation as load_sources.
pub fn load_sources_bytes(
  group : Array[Input],
  read : (String) -> Bytes raise,
) -> Map[String, Array[Pose]] raise {
  load_group(group, fn(g, id, offset) raise {
    if g.format == "kitti" || g.format == "euroc" {
      dataset(@utf8.decode_lossy(read(g.path)), g, offset)
    } else {
      parse_bytes(read(g.path), g.path, tum_id=id, offset~)
    }
  })
}

///|
fn load_group(
  group : Array[Input],
  load : (Input, String, Int64) -> Map[String, Array[Pose]] raise,
) -> Map[String, Array[Pose]] raise {
  let data = Map([])
  for g in group {
    if g.path.contains_any(chars=",|\n\r\"") {
      fail("unsupported CSV source label")
    }
    validate_format(g)
    let rows = load(
      g,
      if g.format == "tum" {
        g.id
      } else {
        ""
      },
      ns(g.offset_ns),
    )
    for id, s in rows {
      if data.contains(id) {
        fail("duplicate stream \{id}")
      }
      data[id] = s
    }
  }
  data
}

///|
/// Evaluate two in-memory documents. Defaults to exact matching in the input
/// frame, anchored on the first sorted reference ID. No filesystem access.
pub fn evaluate_text(
  reference : String,
  estimate : String,
  config_json? : String,
  tum_id? : String,
  threshold_m~ : Double = 0.1,
  interpolate_ns? : Int64,
  emit? : (String) -> Unit raise,
) -> Report raise {
  let cfg = match (config_json, tum_id) {
    (Some(_), Some(_)) => fail("choose config_json or tum_id")
    (Some(s), None) => decode(s)
    (None, id) => {
      fn source(name : String) -> Input raise {
        match id {
          None => input(name + ".csv", "memory")
          Some("") => fail("empty TUM ID")
          Some(robot) =>
            { ..input(name + ".tum", "memory"), format: "tum", id: robot, }
        }
      }
      {
        ..example("pair"),
        reference: [source("reference")],
        estimate: [source("estimate")],
        alignment: "none",
      }
    }
  }
  if cfg.reference.length() != 1 ||
    cfg.estimate.length() != 1 ||
    cfg.trace != "" {
    fail("evaluate_text requires one document per side and no trace files")
  }
  let x = load_sources(cfg.reference, fn(_) { reference })
  let y = load_sources(cfg.estimate, fn(_) { estimate })
  let cfg = if config_json is None {
    let ids = x.keys().to_array()
    ids.sort()
    if ids.is_empty() {
      fail("empty reference")
    }
    { ..cfg, anchor: ids[0], }
  } else {
    cfg
  }
  evaluate_stream(
    cfg,
    x,
    y,
    trace("", ""),
    threshold_m~,
    interpolate_ns?,
    emit?,
  )
}
