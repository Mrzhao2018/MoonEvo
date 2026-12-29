///|
let request : StringBuilder = StringBuilder()

///|
let result : Ref[String] = Ref("")

///|
#export_name("reset")
pub fn reset() -> Unit {
  request.reset()
  result.val = ""
}

///|
#export_name("append")
pub fn append(cp : Int32) -> Unit {
  request.write_char(cp.to_char().unwrap())
}

///|
#export_name("unit_at")
pub fn unit_at(i : Int32) -> Int32 {
  result.val[i].to_int()
}

///|
#export_name("compute")
pub fn compute() -> Int32 {
  let data = run(request.to_string()) catch {
    err => Json::object({ "error": @json.to_json(err.to_string()) })
  }
  result.val = data.stringify()
  result.val.length()
}

///|
// Retain aggregate values only. Sync diagnostics, fit ticks and per-frame
// shapes can otherwise dwarf the comparison itself for a long experiment.
fn segment_row(summary : Json) -> Json raise {
  guard summary is Object(s) &&
    s["events"] is Array(events) &&
    s["shapes"] is Array(shapes) else {
    fail("invalid segment summary")
  }
  let mut tracking = 0
  let mut missing = 0
  for event in events {
    match event {
      { "kind": "tracking", .. } => tracking += 1
      { "kind": "missing", .. } => missing += 1
      _ => fail("invalid segment event")
    }
  }
  let mut loss = 0
  let mut unknown = 0
  for shape in shapes {
    if shape is { "actual": { "rank": Number(rank, ..), .. }, .. } {
      if rank < 3.0 {
        loss += 1
      }
    } else {
      unknown += 1
    }
  }
  let count = fn(n : Int32) {
    if shapes.is_empty() {
      @json.null
    } else {
      @json.to_json(n)
    }
  }
  {
    "segment_ns": s["segment_ns"],
    "frames": s["frames"],
    "complete": s["complete"],
    "metrics": s["metrics"],
    "peaks": s["peaks"],
    "stability": s["stability"],
    "tracking": tracking,
    "missing": missing,
    "rank_loss": count(loss),
    "rank_unknown": count(unknown),
  }
}

///|
fn run(text : String) -> Json raise {
  guard @json.parse(text, reject_duplicate_keys=true) is Object(o) else {
    fail("expected request")
  }
  if o.get("miluv") is Some(data) {
    return { "review": flight_review(decode_flight(data)) }
  }
  let get = fn(key : String) {
    match o.get(key) {
      Some(String(s)) => s
      _ => ""
    }
  }
  let demo = get("demo")
  let comparison = if demo == "loop" {
    Some(loop_comparison())
  } else if o.get("algorithms") is Some(Array(entries)) {
    guard entries.length() >= 2 && entries.length() <= 4 else {
      fail("expected 2–4 estimates")
    }
    let load = fn(text : String, format : String, source : String) raise {
      guard (format == "kitti") == (get("format") == "kitti") else {
        fail("KITTI requires frame indices on both sides")
      }
      let src = {
        ..@e.input(source, "local"),
        format,
        id: if format == "csv" {
          ""
        } else {
          "A"
        },
      }
      let rows = @e.load_sources([src], fn(_) { text })
      guard rows.length() == 1 else { fail("one robot per file required") }
      rows.values().to_array()[0]
    }
    let reference = load(get("reference"), get("format"), "reference.csv")
    guard reference.length() * entries.length() <= 40000 else {
      fail("comparison sample budget exceeded; use CLI")
    }
    let inputs = []
    for i, entry in entries {
      guard entry is { "label": String(label), "text": String(content), .. } else {
        fail("invalid algorithm")
      }
      inputs.push(
        (label, load(content, get("estimate_format"), "estimate-\{i}")),
      )
    }
    Some((reference, inputs))
  } else {
    None
  }
  if comparison is Some((reference, inputs)) {
    let positions : Array[Array[Json]] = Array::makei(inputs.length(), _ => [])
    let point = fn(p : @e.V) { @json.to_json([p.x, p.y, p.z]) }
    let tol = if get("tolerance_ns") == "" {
      0L
    } else {
      @e.ns(get("tolerance_ns"))
    }
    let window : Array[String] = match o.get("eval_ns") {
      Some(value) => @json.from_json(value)
      None => []
    }
    let selected = match @e.interval(window) {
      None => reference
      Some((lo, hi)) => reference.filter(p => p.t >= lo && p.t < hi)
    }
    let report = @e.compare_tracks(
      reference,
      inputs,
      alignment=if demo == "loop" && get("alignment") == "" {
        "se3"
      } else {
        get("alignment")
      },
      tolerance_ns=tol,
      eval_ns=window,
      on_position=fn(j, p) {
        positions[j].push(
          match p {
            None => @json.null
            Some(v) => point(v)
          },
        )
      },
    )
    return {
      "race": report,
      "race_stats": race_stats(report, selected),
      "positions": @json.to_json(positions),
      "truth": @json.to_json(selected.map(p => point(p.p))),
    }
  }
  if o.get("compare") is Some(Array(entries)) {
    let inputs = []
    for entry in entries {
      guard entry is Object(fields) &&
        fields.get("label") is Some(String(name)) &&
        fields.get("summary") is Some(summary) &&
        fields.get("csv") is Some(String(csv)) else {
        fail("invalid comparison entry")
      }
      inputs.push((name, summary, csv))
    }
    let compared = @e.compare_reports(inputs)
    return { "comparison": compared, "table": @e.comparison_table(compared) }
  }
  let input = fn(key : String, estimated : Bool) {
    match demo {
      "timing" => @e.timing(estimated)
      "corridor" => @e.corridor(estimated)
      "nominal" => @e.corridor(false)
      "ideal" => @e.tetra(false)
      "flight" => @e.tetra(estimated, smooth=true)
      "tetra" => @e.tetra(estimated)
      "direction" => @e.direction(estimated)
      "pair" => @e.pair(estimated)
      _ => get(key)
    }
  }
  let ref_text = input("reference", false)
  let est_text = input("estimate", true)
  let custom = get("config")
  let mut cfg = if custom == "" {
    @e.example(
      if demo == "timing" {
        "timing"
      } else if demo == "corridor" ||
        demo == "nominal" ||
        demo == "flight" ||
        demo == "tetra" ||
        demo == "ideal" {
        "tetra"
      } else {
        "pair"
      },
    )
  } else {
    @e.decode(custom)
  }
  if demo == "slam" {
    let source = fn(path : String) {
      { ..@e.input(path, "local"), format: "tum", id: "A", }
    }
    cfg = {
      ..cfg,
      alignment: "sim3",
      reference: [source("reference.csv")],
      estimate: [source("estimate.csv")],
    }
  }
  if demo == "corridor" || demo == "nominal" {
    cfg = {
      ..cfg,
      reference: [@e.input("reference.csv", "synthetic_corridor")],
      estimate: [@e.input("estimate.csv", "synthetic_corridor")],
    }
  }
  if cfg.reference.length() != 1 ||
    cfg.estimate.length() != 1 ||
    cfg.trace != "" {
    fail("expected one file per side without flight trace")
  }
  if custom == "" && demo == "" {
    let format = if get("format") == "" { "csv" } else { get("format") }
    let source = fn(file : @e.Input, kind : String) {
      {
        ..file,
        format: kind,
        id: if kind == "csv" {
          ""
        } else {
          "A"
        },
        source: "local",
      }
    }
    let other = if get("estimate_format") == "" {
      format
    } else {
      get("estimate_format")
    }
    let offset = if get("offset_ns") == "" { "0" } else { get("offset_ns") }
    let tol = if get("tolerance_ns") == "" { "0" } else { get("tolerance_ns") }
    cfg = {
      ..cfg,
      alignment: if get("alignment") == "" {
        cfg.alignment
      } else {
        get("alignment")
      },
      reference: [source(cfg.reference[0], format)],
      estimate: [{ ..source(cfg.estimate[0], other), offset_ns: offset, }],
      tolerance_ns: tol,
      max_span_ns: tol,
    }
  }
  if (cfg.reference[0].format == "kitti") != (cfg.estimate[0].format == "kitti") {
    fail("KITTI requires frame indices on both sides")
  }
  let (refs, est) = if demo == "slam" {
    loop_slam()
  } else {
    (
      @e.load_sources(cfg.reference, fn(_) { ref_text }),
      @e.load_sources(cfg.estimate, fn(_) { est_text }),
    )
  }
  let ids = refs.keys().to_array()
  ids.sort()
  if custom == "" && demo == "" {
    cfg = { ..cfg, anchor: ids[0], }
  }
  if get("inspect") == "quality" {
    if refs.length() > 64 || est.length() > 64 {
      fail("browser robot budget exceeded")
    }
    return {
      "quality": @e.trajectory_quality(cfg, refs, est),
      "config": @json.to_json(cfg),
    }
  }
  let bound = if get("interpolate_ns") == "" {
    None
  } else {
    Some(@e.ns(get("interpolate_ns")))
  }
  if get("inspect") == "offsets" {
    let id = get("member")
    guard refs.get(id) is Some(r) && est.get(id) is Some(x) else {
      fail("select a member with both tracks")
    }
    if cfg.reference[0].frame != cfg.estimate[0].frame ||
      cfg.reference[0].format == "kitti" ||
      get("sync_mode") == "evo" {
      fail(
        "scan requires a shared frame and timestamped one-to-one or interpolated data",
      )
    }
    guard o.get("offsets_ns") is Some(Array(values)) &&
      values.length() >= 2 &&
      values.length() <= 101 else {
      fail("expected 2–101 offset candidates")
    }
    // scan_offsets retains one error row per candidate for common support.
    if r.length() + x.length() > 2000000 / values.length() {
      fail(
        "扫描样本过多，请减少候选数、截取片段或使用 CLI",
      )
    }
    let offsets : Array[Int64] = []
    let base = @e.ns(cfg.estimate[0].offset_ns)
    for i, value in values {
      guard value is String(s) else { fail("expected nanosecond string") }
      let dt = @e.ns(s)
      ignore(@e.shift(base, dt))
      if i > 0 && dt <= offsets[i - 1] {
        fail("expected increasing offsets")
      }
      offsets.push(dt)
    }
    guard offsets.contains(0L) else { fail("include zero as baseline") }
    let scan = @e.scan_offsets(
      r,
      x,
      offsets,
      @e.ns(cfg.tolerance_ns),
      @e.ns(cfg.max_span_ns),
      eval_ns=cfg.eval_ns,
      interpolate_ns?=bound,
    )
    return { "scan": scan }
  }
  guard refs.get(cfg.anchor) is Some(anchor) else { fail("missing anchor") }
  let n = ids.length()
  let pairs = if cfg.pairs.is_empty() {
    n * (n - 1) / 2
  } else {
    cfg.pairs.length()
  }
  if n > 64 || anchor.length() > 500000 / (8 * n + 4 * pairs + 20) {
    fail("browser sample budget exceeded; use a shorter segment or the CLI")
  }
  let threshold_m = @e.event_threshold(get("threshold_m"))
  let evo_sync = get("sync_mode") == "evo"
  let rotation = demo == "slam" || get("rotation") == "yes"
  let inspection = get("inspect")
  if inspection == "segment" || inspection == "segments" {
    let trace = @e.trace("", "")
    let summarize = fn(segment_ns : (Int64, Int64)) raise {
      let report = @e.evaluate_stream(
        cfg,
        refs,
        est,
        trace,
        segment_ns~,
        evo_sync~,
        rotation~,
        threshold_m~,
        interpolate_ns?=bound,
      )
      report.summary
    }
    if inspection == "segment" {
      let window = (@e.ns(get("first_ns")), @e.ns(get("last_ns")))
      return { "segment": summarize(window) }
    }
    guard o.get("segments_ns") is Some(Array(values)) &&
      values.length() >= 2 &&
      values.length() <= 6 else {
      fail("expected 2–6 segments")
    }
    let windows : Array[(Int64, Int64)] = []
    for value in values {
      guard value is [String(first), String(last)] else {
        fail("expected two nanosecond strings per segment")
      }
      let window = (@e.ns(first), @e.ns(last))
      guard !windows.contains(window) else { fail("duplicate segment") }
      windows.push(window)
    }
    let rows = windows.map(window => segment_row(summarize(window)))
    return { "segments": Json::array(rows) }
  }
  let times : Array[String] = []
  let fleet : Array[FleetFrame] = []
  let orientations : Map[String, Array[Json]] = Map([])
  let tracks : Map[String, Array[Json]] = Map([])
  let point = fn(p : @e.V?) {
    match p {
      Some(u) => @json.to_json([u.x, u.y, u.z])
      None => @json.null
    }
  }
  let vectors : Map[String, Array[Json]] = Map([])
  let csv = StringBuilder()
  let ticks : Array[Int64] = []
  let paired : Array[(@e.V, @e.V)?] = []
  let residuals : Map[String, Array[Json]] = Map([])
  let report = @e.evaluate(
    cfg,
    refs,
    est,
    @e.trace("", ""),
    fn(row) { csv.write_string(row) },
    evo_sync~,
    rotation~,
    threshold_m~,
    interpolate_ns?=bound,
    on_pair=fn(a, b, r, s, x, y) {
      if x is Some(p) && y is Some(q) {
        fleet[fleet.length() - 1].observe(a, b, p.p, q.p)
      }
      for
        (id, p, q, u, v) in [
          (a + "|" + b, r, s, x, y),
          (b + "|" + a, s, r, y, x),
        ] {
        let rows = vectors.get_or_init(id, fn() { [] })
        if (p, q, u, v) is (Some(m), Some(n), Some(o), Some(z)) &&
          @e.body_vector(m, n) is Some(target) &&
          @e.body_vector(o, z) is Some(actual) {
          rows.push(@json.to_json([point(Some(target)), point(Some(actual))]))
        } else {
          rows.push(@json.null)
        }
      }
    },
    on_residual?=if n == 1 {
      Some(fn(mode, _, delta, angle) {
        if mode == "raw" && delta is None {
          paired[paired.length() - 1] = None
        }
        residuals
        .get_or_init(mode, fn() { [] })
        .push(@json.to_json([point(delta), point(angle)]))
      })
    } else {
      None
    },
    on_orientation=fn(id, rotation) {
      orientations
      .get_or_init(id, fn() { [] })
      .push(
        match rotation {
          Some(rows) => @json.to_json(rows.map(row => [row.x, row.y, row.z]))
          None => @json.null
        },
      )
    },
    on_pose=fn(t, id, r, x) {
      if n > 1 {
        if fleet.is_empty() || fleet[fleet.length() - 1].time != t {
          fleet.push(fleet_frame(t))
        }
        fleet[fleet.length() - 1].pose(r, x)
      }
      if id == cfg.anchor {
        times.push(t.to_string())
        if n == 1 {
          ticks.push(t)
          paired.push(
            match (r, x) {
              (Some(a), Some(b)) => Some((a, b))
              _ => None
            },
          )
        }
      }
      tracks
      .get_or_init(id, fn() { [] })
      .push(@json.to_json([point(r), point(x)]))
    },
  )
  let travel : Map[String, Array[Json]] = Map([])
  if n == 1 {
    for k in [1, 10, 20, 50, 100] {
      if k < ticks.length() {
        travel[k.to_string()] = @e.travel_ratios(ticks, paired, k).map(value => {
          match value {
            Some(x) => @json.to_json(x)
            None => @json.null
          }
        })
      }
    }
  }
  {
    "travel": @json.to_json(travel),
    "fleet": if n > 1 {
      fleet_projection(fleet, n, pairs)
    } else {
      @json.null
    },
    "documents": @json.to_json(@e.publications(report)),
    "overview": @e.overview(report, cfg),
    "vectors": @json.to_json(vectors),
    "time": @json.to_json(times),
    "orientations": @json.to_json(orientations),
    "tracks": @json.to_json(tracks),
    "residuals": @json.to_json(residuals),
    "summary": report.summary,
    "csv": csv.to_string(),
    "ids": @json.to_json(ids),
  }
}
