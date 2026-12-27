///|
pub const VERSION = "1.1.0-dev.1"

///|
pub(all) struct Trace {
  lines : Map[Int64, Int32]
  fallback : Map[Int64, String]
}

///|
pub fn trace(lines : String, checks : String) -> Trace raise {
  let out : Trace = { lines: Map([]), fallback: Map([]), }
  for i, text in [lines, checks] {
    for row in document_text(text).split("\n") {
      let a = row.trim().split(",").to_array()
      if row.trim().is_empty() || a[0] == "t_ns" || a[0] == "jsonl_line" {
        continue
      }
      if a.length() < 3 {
        fail("bad trace")
      }
      if i == 0 {
        let t = ns(a[0].to_owned())
        if a.length() != 6 ||
          a[4] != "True" ||
          a[5] != "True" ||
          out.lines.contains(t) {
          fail("invalid or duplicate trace row")
        }
        out.lines[t] = @string.parse_int(a[1])
      } else {
        let t = ns(a[1].to_owned())
        if !out.lines.contains(t) || out.fallback.contains(t) {
          fail("unknown or duplicate fallback time")
        }
        out.fallback[t] = a[2].to_owned()
      }
    }
  }
  out
}

///|
pub(all) struct Report {
  transforms : Map[String, Transform?]
  summary : Json
  alignment : Json
  metrics : Map[String, Stats]
  plots : Map[String, Array[(Double, Double)?]]
}

///|
priv struct Bucket {
  values : Array[Double]
  mut total : Int32
  mut peak : Double
  mut first : Int64
  mut last : Int64
  mut reason : String
}

///|
priv struct Collector {
  data : Map[String, Bucket]
  emit : ((String) -> Unit raise)?
  plots : Map[String, Array[(Double, Double)?]]
  trace : Trace
}

///|
fn Collector::plot(c : Collector, key : String, p : (Double, Double)?) -> Unit {
  c.plots.get_or_init(key, fn() { [] }).push(p)
}

///|
// Bind repeated per-robot keys once. Register on first use to retain
// report order and omit metrics that never receive a sample.
priv struct Series {
  id : String
  metric : String
  name : String
  bucket : Bucket
}

///|
fn series(id : String, metric : String) -> Series {
  {
    id,
    metric,
    name: metric + ":" + id,
    bucket: {
      values: [],
      total: 0,
      peak: -1.0,
      first: 0L,
      last: 0L,
      reason: "",
    },
  }
}

///|
fn Series::record(
  s : Series,
  c : Collector,
  t : Int64,
  value : Double?,
  lines : String,
  why : String,
) -> Unit raise {
  if s.bucket.total == 0 {
    c.data[s.name] = s.bucket
  }
  c.collect(s.bucket, t, s.id, s.metric, value, lines, why)
}

///|
fn Collector::record(
  c : Collector,
  t : Int64,
  id : String,
  key : String,
  value : Double?,
  lines : String,
  why : String,
) -> Unit raise {
  let bucket = c.data.get_or_init(key + ":" + id, fn() {
    { values: [], total: 0, peak: -1.0, first: t, last: t, reason: "", }
  })
  c.collect(bucket, t, id, key, value, lines, why)
}

///|
fn Collector::collect(
  c : Collector,
  bucket : Bucket,
  t : Int64,
  id : String,
  key : String,
  value : Double?,
  lines : String,
  why : String,
) -> Unit raise {
  bucket.total += 1
  match value {
    Some(x) => {
      bucket.values.push(x)
      if x.abs() > bucket.peak + 1.0e-12 {
        bucket.peak = x.abs()
        bucket.first = t
        bucket.last = t
      } else if (x.abs() - bucket.peak).abs() < 1.0e-12 {
        bucket.last = t
      }
    }
    None => bucket.reason = why
  }
  if c.emit is Some(write) {
    let row = match c.trace.lines.get(t) {
      Some(x) => x.to_string()
      None => ""
    }
    let flag = c.trace.fallback.get_or_default(t, "")
    match value {
      Some(x) => write("\{t},\{id},\{key},\{x},1,,\{lines},\{row},\{flag}\n")
      None => write("\{t},\{id},\{key},,0,\{why},\{lines},\{row},\{flag}\n")
    }
  }
}

///|
// Keep association results in columns. Each frame indexes the same streams,
// including None slots, so a gap never shifts the following samples.
priv struct PoseRow {
  columns : Map[String, Array[Pose?]]
  index : Int32
}

///|
fn PoseRow::get(row : PoseRow, id : String) -> Pose? {
  row.columns[id][row.index]
}

///|
#alias("_[_]")
fn PoseRow::require(row : PoseRow, id : String) -> Pose {
  row.get(id).unwrap()
}

///|
priv struct Frame {
  t : Int64
  x : PoseRow
  y : PoseRow
}

///|
fn complete(f : Frame, ids : Array[String], span : Int64) -> Bool {
  let mut lo = @int64.MAX_VALUE
  let mut hi = @int64.MIN_VALUE
  for id in ids {
    guard f.x.get(id) is Some(p) && f.y.get(id) is Some(q) else { return false }
    lo = lo.min(p.t).min(q.t)
    hi = hi.max(p.t).max(q.t)
  }
  within(lo, hi, span)
}

///|
fn refs(f : Frame, id : String) -> String {
  let line = fn(p : Pose?) {
    match p {
      Some(r) => "\{r.source}#\{r.line}"
      None => "-"
    }
  }
  line(f.y.get(id)) + "|" + line(f.x.get(id))
}

///|
fn shape_json(s : Shape?) -> Json {
  let j = nullable(s)
  if j is Object(obj) && s is Some(a) && a.condition is None {
    obj["condition"] = @json.null
    obj["condition_reason"] = "rank_deficient"
  }
  j
}

///|
fn shape_for(poses : PoseRow, cfg : Config) -> Shape raise {
  formation(
    cfg.leaders.map(id => cfg.template[id]),
    cfg.leaders.map(id => poses[id].p),
    max_condition=cfg.max_condition,
  )
}

///|
fn diagnose(
  c : Collector,
  f : Frame,
  cfg : Config,
  ids : Array[String],
  target : Shape?,
  actual : Shape?,
  sec : Double,
  span : Int64,
) -> Unit raise {
  let t = f.t
  let lines = if c.emit is None {
    ""
  } else {
    cfg.leaders.map(id => refs(f, id)).join("|")
  }
  let why = "missing_leader_or_span"
  for (prefix, s) in [("actual", actual), ("target", target)] {
    for k in 0..<3 {
      c.record(
        t,
        "team",
        prefix + "_sigma" + (k + 1).to_string(),
        s.map(x => x.sigma[k]),
        lines,
        why,
      )
    }
    c.record(
      t,
      "team",
      prefix + "_rank",
      s.map(x => x.rank.to_double()),
      lines,
      why,
    )
    c.record(t, "team", prefix + "_det", s.map(x => x.determinant), lines, why)
    c.record(t, "team", prefix + "_volume", s.map(x => x.volume), lines, why)
    c.record(
      t,
      "team",
      prefix + "_condition",
      match s {
        Some(x) => x.condition
        None => None
      },
      lines,
      if s is None {
        why
      } else {
        "rank_deficient"
      },
    )
    c.plot(prefix + "_rank", s.map(x => (sec, x.rank.to_double())))
    c.plot(prefix + "_sigma3", s.map(x => (sec, x.sigma[2])))
    c.plot(prefix + "_volume", s.map(x => (sec, x.volume)))
  }
  for id in ids {
    if cfg.leaders.contains(id) {
      continue
    }
    let residual = if actual is Some(a) && complete(f, cfg.leaders + [id], span) {
      Some(f.x[id].p.sub(a.predict(cfg.template[id])).norm())
    } else {
      None
    }
    c.record(
      t,
      id,
      "holdout",
      residual,
      if c.emit is None {
        ""
      } else {
        lines + "|" + refs(f, id)
      },
      "missing_leader_follower_or_span",
    )
    c.plot("holdout:" + id, residual.map(x => (sec, x)))
  }
}

///|
pub fn evaluate(
  cfg : Config,
  reference : Map[String, Array[Pose]],
  estimate : Map[String, Array[Pose]],
  tr : Trace,
  emit : (String) -> Unit,
  threshold_m~ : Double = 0.1,
  rotation~ : Bool = false,
  evo_sync~ : Bool = false,
  interpolate_ns? : Int64,
  on_pair? : (String, String, Pose?, Pose?, Pose?, Pose?) -> Unit,
  on_pose? : (Int64, String, V?, V?) -> Unit,
  on_orientation? : (String, Array[V]?) -> Unit,
  on_residual? : (String, String, V?, V?) -> Unit,
) -> Report raise {
  evaluate_stream(
    cfg,
    reference,
    estimate,
    tr,
    emit=fn(row) { emit(row) },
    threshold_m~,
    rotation~,
    evo_sync~,
    interpolate_ns?,
    on_pair?,
    on_pose?,
    on_orientation?,
    on_residual?,
  )
}

///|
/// Evaluate with an optional fallible CSV sink. Omitting it avoids serializing
/// sample rows. A sink error stops the evaluation and propagates to the caller.
/// Optional segment_ns selects two inclusive ticks inside the original eval
/// window. Pairing, fitting and the original evaluation cadence are preserved.
/// All-missing segments report coverage and missing events instead of failing.
pub fn evaluate_stream(
  cfg : Config,
  reference : Map[String, Array[Pose]],
  estimate : Map[String, Array[Pose]],
  tr : Trace,
  emit? : (String) -> Unit raise,
  segment_ns? : (Int64, Int64),
  threshold_m~ : Double = 0.1,
  rotation~ : Bool = false,
  evo_sync~ : Bool = false,
  interpolate_ns? : Int64,
  on_pair? : (String, String, Pose?, Pose?, Pose?, Pose?) -> Unit,
  on_pose? : (Int64, String, V?, V?) -> Unit,
  on_orientation? : (String, Array[V]?) -> Unit,
  on_residual? : (String, String, V?, V?) -> Unit,
) -> Report raise {
  let ids = reference.keys().to_array()
  ids.sort()
  if !reference.contains(cfg.anchor) || ids.is_empty() {
    fail("missing anchor")
  }
  validate_config(cfg)
  // Direct callers can supply poses without going through the file loaders.
  // Check labels before emitting any CSV, including its header.
  if emit is Some(_) {
    for streams in [reference, estimate] {
      for _, stream in streams {
        let mut previous = ""
        for pose in stream {
          if pose.source != previous {
            validate_source_label(pose.source)
            previous = pose.source
          }
        }
      }
    }
  }
  guard threshold_m.is_finite() && threshold_m > 0.0 else {
    fail("expected positive event threshold (m)")
  }
  let tol = ns(cfg.tolerance_ns)
  let span = ns(cfg.max_span_ns)
  let fw = interval(cfg.fit_ns)
  let ew = interval(cfg.eval_ns)
  let measured : Map[String, Array[Pose?]] = Map([])
  let planned : Map[String, Array[Pose?]] = Map([])
  let sync : Map[String, Json] = Map([])
  let axis = if evo_sync {
    guard ids.length() == 1 &&
      estimate.length() == 1 &&
      estimate.get(cfg.anchor) is Some(est) &&
      interpolate_ns is None &&
      tr.lines.is_empty() else {
      fail("evo sync requires one robot without interpolation or trace")
    }
    let (ticks, r, x) = evo_pairs(reference[cfg.anchor], est, tol)
    planned[cfg.anchor] = r.poses
    measured[cfg.anchor] = x.poses
    sync["reference:" + cfg.anchor] = r.diagnostics
    sync["est:" + cfg.anchor] = x.diagnostics
    ticks
  } else {
    let axis = reference[cfg.anchor].map(p => p.t)
    for (side, streams) in [("reference", reference), ("est", estimate)] {
      if streams.length() != ids.length() {
        fail("different fleet")
      }
      for id in ids {
        guard streams.get(id) is Some(stream) else {
          fail("missing robot \{id}")
        }
        let s = match interpolate_ns {
          Some(bound) => {
            if !tr.lines.is_empty() {
              fail("interpolation unavailable with flight trace")
            }
            interpolate(axis, stream, bound)
          }
          None => associate(axis, stream, tol)
        }
        sync[side + ":" + id] = s.diagnostics
        let dest = if side == "reference" { planned } else { measured }
        dest[id] = s.poses
      }
    }
    axis
  }
  let tetra = !cfg.leaders.is_empty()
  if !tr.lines.is_empty() && (!tetra || !ids.contains("7")) {
    fail("expected flight mapping")
  }
  if tetra {
    if cfg.leaders.length() != 4 ||
      ids.iter().any(id => !cfg.template.contains(id)) ||
      cfg.leaders.iter().any(id => !ids.contains(id)) {
      fail("invalid leader/template mapping")
    }
    let q = cfg.leaders.map(id => cfg.template[id])
    ignore(formation(q, q, max_condition=cfg.max_condition))
  }
  let pairs : Array[Array[String]] = cfg.pairs.copy()
  if pairs.is_empty() {
    for i, a in ids {
      for j in (i + 1)..<ids.length() {
        pairs.push([a, ids[j]])
      }
    }
  }
  let seen : Map[String, Bool] = Map([])
  for pair in pairs {
    if pair.length() != 2 ||
      pair[0] == pair[1] ||
      pair.iter().any(id => !ids.contains(id)) {
      fail("bad pair")
    }
    let key = if pair[0] < pair[1] {
      pair[0] + "|" + pair[1]
    } else {
      pair[1] + "|" + pair[0]
    }
    if seen.contains(key) {
      fail("duplicate pair")
    }
    seen[key] = true
  }
  let frames = Array::makei(axis.length(), index => Frame::{
    t: axis[index],
    x: { columns: measured, index, },
    y: { columns: planned, index, },
  })
  let evals = if segment_ns is Some((first, last)) {
    guard first <= last && inside(first, ew) && inside(last, ew) else {
      fail("segment outside evaluation window")
    }
    let selected = frames.filter(f => f.t >= first && f.t <= last)
    guard !selected.is_empty() &&
      selected[0].t == first &&
      selected[selected.length() - 1].t == last else {
      fail("segment endpoints must be evaluation ticks")
    }
    selected
  } else if ew is None {
    frames
  } else {
    frames.filter(f => inside(f.t, ew))
  }
  if evals.is_empty() {
    fail("empty evaluation")
  }
  let train = frames.filter(f => inside(f.t, fw) && complete(f, ids, span))
  if !tr.lines.is_empty() &&
    (axis.length() != tr.lines.length() || ids.length() != 10) {
    fail("flight trace does not cover ten-robot axis")
  }
  let modes : Array[String] = match cfg.alignment {
    "all" => ["individual", "shared"]
    "none" => []
    other => [other]
  }
  let transforms : Map[String, Transform?] = Map([])
  let mut similarity : Similarity? = None
  let warnings : Array[String] = []
  if cfg.reference[0].format == "kitti" {
    warnings.push("kitti_nominal_10hz_frame_index")
  }
  if !tr.lines.is_empty() {
    warnings.push("reconstructed_plan_vs_onboard_estimate")
    warnings.push("pair_targets_from_planned_leaders")
  }
  if !cfg.reference.is_empty() &&
    !cfg.estimate.is_empty() &&
    cfg.reference[0].frame != cfg.estimate[0].frame {
    warnings.push("raw_components_in_different_frames")
  }
  for mode in modes {
    let groups = if mode != "individual" { [ids] } else { ids.map(id => [id]) }
    for group in groups {
      let x = []
      let y = []
      for f in train {
        for id in group {
          x.push(f.x[id].p)
          y.push(f.y[id].p)
        }
      }
      if mode == "sim3" {
        similarity = fit_similarity(x, y)
        if similarity is None {
          fail("degenerate Sim(3) fit")
        }
        continue
      }
      let key = if mode == "shared" { mode } else { "individual:" + group[0] }
      transforms[key] = fit(x, y)
      if transforms[key] is None {
        warnings.push("degenerate:" + key)
      }
    }
  }
  let c : Collector = { data: Map([]), emit, plots: Map([]), trace: tr, }
  if emit is Some(write) {
    write(
      "t_ns,id,metric,value,valid,reason,source_lines,jsonl_line,fallback_id\n",
    )
  }
  let shapes : Array[Json] = []
  let repeats : Map[String, Int32] = Map([])
  let run_lengths = Array::make(ids.length(), 0)
  let sources : Map[String, String] = Map([])
  let channels = ids.map(id => {
    (
      series(id, "raw"),
      series(id, "dx"),
      series(id, "dy"),
      series(id, "dz"),
      series(id, "rpe"),
      "ref:" + id,
      modes.map(mode => {
        let k = if mode == "shared" { "shared" } else { "individual:" + id }
        let tf = if mode == "sim3" {
          similarity.map(s => s.rigid)
        } else {
          transforms[k]
        }
        (series(id, mode), tf)
      }),
    )
  })
  let mut full = 0
  let mut previous_valid = true
  let mut smallest = 1.0e300
  let gaps : Array[Json] = []
  let mut gap_start = 0L
  for i, f in evals {
    let t = f.t
    if !tr.lines.is_empty() && !tr.lines.contains(t) {
      fail("trace mismatch")
    }
    let sec = t.to_double() / 1.0e9
    let ok = complete(f, ids, span)
    if ok {
      full += 1
    }
    let leaders_ok = tetra && complete(f, cfg.leaders, span)
    let actual = if leaders_ok { Some(shape_for(f.x, cfg)) } else { None }
    let target = if leaders_ok { Some(shape_for(f.y, cfg)) } else { None }
    if tetra {
      if !leaders_ok && previous_valid {
        gap_start = t
      }
      if leaders_ok && !previous_valid {
        gaps.push({ "start_ns": gap_start.to_string(), "end_ns": t.to_string() })
      }
      previous_valid = leaders_ok
      if actual is Some(a) &&
        a.rank < 3 &&
        !warnings.contains("actual_dimension_loss") {
        warnings.push("actual_dimension_loss")
      }
      shapes.push({
        "t_ns": t.to_string(),
        "actual": shape_json(actual),
        "reason": if leaders_ok {
          @json.null
        } else {
          Json::string("missing_leader_or_span")
        },
        "target": shape_json(target),
      })
      diagnose(c, f, cfg, ids, target, actual, sec, span)
      if actual is Some(s) && s.volume < smallest {
        smallest = s.volume
        for (label, data) in [("plan", f.y), ("measured", f.x)] {
          let path : Array[(Double, Double)?] = []
          for k in [0, 1, 2, 0, 3, 1, 2, 3] {
            let p = data[cfg.leaders[k]].p
            path.push(Some((p.x - 0.45 * p.y, p.z + 0.25 * p.y)))
          }
          c.plots[label] = path
        }
      }
    }
    // Compute each member's source label once per tick, not twice per pair.
    for slot, id in ids {
      let (raw, dx, dy, dz, rpe_series, ref_key, aligned_series) = channels[slot]
      let valid = if ids.length() == 1 { ok } else { complete(f, [id], span) }
      if on_orientation is Some(visit) {
        visit(
          id,
          match f.x.get(id) {
            Some(p) => p.rot
            None => None
          },
        )
      }
      if on_pose is Some(visit) {
        visit(t, id, f.y.get(id).map(p => p.p), f.x.get(id).map(p => p.p))
      }
      let lines = if emit is None {
        ""
      } else {
        let label = refs(f, id)
        sources[id] = label
        label
      }
      let delta = if valid { Some(f.x[id].p.sub(f.y[id].p)) } else { None }
      let why = "missing_or_span"
      let err = delta.map(d => d.norm())
      raw.record(c, t, err, lines, why)
      if on_residual is Some(visit) {
        visit(
          "raw",
          id,
          delta,
          if valid {
            rotation_vector_deg(f.y[id], f.x[id])
          } else {
            None
          },
        )
      }
      if rotation {
        c.record(
          t,
          id,
          "rotation_deg",
          if valid {
            rotation_error_deg(f.y[id], f.x[id])
          } else {
            None
          },
          lines,
          if valid {
            "no_orientation"
          } else {
            why
          },
        )
      }
      c.plot(raw.name, err.map(x => (sec, x)))
      dx.record(c, t, delta.map(d => d.x), lines, why)
      dy.record(c, t, delta.map(d => d.y), lines, why)
      dz.record(c, t, delta.map(d => d.z), lines, why)
      if !tr.lines.is_empty() {
        if id == "7" {
          if tr.fallback.get(t) == Some(id) {
            c.plot("flag", err.map(x => (sec, x)))
          }
          if i > 0 &&
            valid &&
            evals[i - 1].x.get(id) is Some(prev) &&
            prev.p == f.x[id].p {
            c.plot("repeat", Some((sec, 0.0)))
          }
        }
        if tr.fallback.get(t) != Some(id) {
          c.record(t, id, "unflagged", err, lines, why)
        }
        if i > 0 &&
          valid &&
          evals[i - 1].x.get(id) is Some(last) &&
          last.p == f.x[id].p {
          repeats[id] = repeats.get_or_default(id, 0) + 1
        }
      }
      run_lengths[slot] = if valid { run_lengths[slot] + 1 } else { 0 }
      if i >= cfg.step {
        let start = i - cfg.step
        let cont = run_lengths[slot] > cfg.step
        let g = evals[start]
        let value = if cont {
          rpe(g.y[id], f.y[id], g.x[id], f.x[id])
        } else {
          None
        }
        let origins = if emit is None { "" } else { refs(g, id) + "|" + lines }
        let reason = if cont { "no_orientation" } else { "gap" }
        rpe_series.record(c, t, value, origins, reason)
        if rotation {
          c.record(
            t,
            id,
            "rpe_rotation_deg",
            if cont {
              rotation_rpe_deg(g.y[id], f.y[id], g.x[id], f.x[id])
            } else {
              None
            },
            origins,
            reason,
          )
        }
      }
      for (channel, tf) in aligned_series {
        let aligned = if ok && tf is Some(a) {
          let p = f.x[id].p
          Some(if similarity is Some(s) { s.apply(p) } else { a.apply(p) })
        } else {
          None
        }
        if on_residual is Some(visit) {
          let angular = if ok && tf is Some(a) {
            rotation_vector_deg(f.y[id], a.pose(f.x[id]))
          } else {
            None
          }
          visit(channel.metric, id, aligned.map(p => p.sub(f.y[id].p)), angular)
        }
        channel.record(
          c,
          t,
          aligned.map(p => p.sub(f.y[id].p).norm()),
          lines,
          if !ok {
            "incomplete_frame"
          } else {
            "degenerate"
          },
        )
        if rotation {
          let angle = if ok && tf is Some(a) {
            rotation_error_deg(f.y[id], a.pose(f.x[id]))
          } else {
            None
          }
          c.record(
            t,
            id,
            channel.metric + "_rotation_deg",
            angle,
            lines,
            if !ok {
              "incomplete_frame"
            } else if tf is None {
              "degenerate"
            } else {
              "no_orientation"
            },
          )
        }
        c.plot(channel.name, aligned.map(p => (p.x, p.y)))
      }
      c.plot(
        ref_key,
        if valid {
          Some((f.y[id].p.x, f.y[id].p.y))
        } else {
          None
        },
      )
    }
    let extra = if emit is None || tr.lines.is_empty() {
      ""
    } else {
      "|" + cfg.leaders.map(id => sources[id]).join("|")
    }
    for pair in pairs {
      let a = pair[0]
      let b = pair[1]
      let key = a + "|" + b
      let valid = complete(f, pair, span) &&
        (tr.lines.is_empty() || target is Some(_))
      let reference_side = if valid {
        let point = fn(id : String) {
          if !tr.lines.is_empty() && target is Some(s) {
            s.predict(cfg.template[id])
          } else {
            f.y[id].p
          }
        }
        Some(point(a).sub(point(b)).norm())
      } else {
        None
      }
      let measured = if valid {
        Some(f.x[a].p.sub(f.x[b].p).norm())
      } else {
        None
      }
      let delta = if reference_side is Some(y) && measured is Some(x) {
        Some(x - y)
      } else {
        None
      }
      let lines = if emit is None {
        ""
      } else {
        sources[a] + "|" + sources[b] + extra
      }
      c.record(t, key, "distance", delta, lines, "missing_or_span")
      c.record(
        t,
        key,
        "distance_abs",
        delta.map(d => d.abs()),
        lines,
        "missing_or_span",
      )
      // The orientation of the first ID defines the body frame.
      if on_pair is Some(visit) {
        if valid {
          visit(a, b, f.y.get(a), f.y.get(b), f.x.get(a), f.x.get(b))
        } else {
          visit(a, b, None, None, None, None)
        }
      }
      let (pos, angle) = if valid {
        relative_errors(f.y[a], f.y[b], f.x[a], f.x[b])
      } else {
        (None, None)
      }
      let reason = if valid { "no_orientation" } else { "missing_or_span" }
      c.record(t, key, "relative_position_m", pos, lines, reason)
      c.record(t, key, "relative_rotation_deg", angle, lines, reason)
      if pair == pairs[0] {
        c.plot("spacing_ref", reference_side.map(d => (sec, d)))
        c.plot("spacing_est", measured.map(d => (sec, d)))
      }
    }
  }
  if !previous_valid {
    gaps.push({ "start_ns": gap_start.to_string(), "end_ns": @json.null })
  }
  let metrics : Map[String, Stats] = Map([])
  if cfg.step >= evals.length() {
    for id in ids {
      metrics["rpe:" + id] = stats([], 0, reason="insufficient_frames")
      if rotation {
        metrics["rpe_rotation_deg:" + id] = stats(
          [],
          0,
          reason="insufficient_frames",
        )
      }
    }
  }
  let peaks : Map[String, Json] = Map([])
  for key, b in c.data {
    if b.values.iter().any(d => !d.is_finite() || d.abs() > 1.0e145) {
      fail("numeric overflow")
    }
    metrics[key] = stats(b.values, b.total, reason=b.reason)
    if b.peak >= 0.0 {
      peaks[key] = {
        "abs": b.peak,
        "first_ns": b.first.to_string(),
        "last_ns": b.last.to_string(),
        "first_jsonl_line": nullable(tr.lines.get(b.first)),
      }
    }
  }
  for mode in ["raw"] + modes {
    if ids.length() == 1 {
      let single = metrics[mode + ":" + ids[0]]
      if single.valid == 0 {
        if segment_ns is None && (mode == "raw" || mode == cfg.alignment) {
          fail("no valid samples: \{mode}")
        }
        metrics[mode + ":team"] = stats([], evals.length())
      } else {
        metrics[mode + ":team"] = single
      }
      continue
    }
    let all = []
    for id in ids {
      for x in c.data[mode + ":" + id].values {
        all.push(x)
      }
    }
    if tr.lines.is_empty() {
      metrics[mode + ":team"] = stats(all, evals.length() * ids.length())
    } else {
      for (role, leaders) in [("leaders", true), ("followers", false)] {
        let values = []
        let group = ids.filter(id => cfg.leaders.contains(id) == leaders)
        for id in group {
          for x in c.data[mode + ":" + id].values {
            values.push(x)
          }
        }
        metrics[mode + ":" + role] = stats(
          values,
          evals.length() * group.length(),
        )
      }
    }
    if segment_ns is None &&
      all.is_empty() &&
      (mode == "raw" || mode == cfg.alignment) {
      fail("no valid samples: \{mode}")
    }
  }
  if segment_ns is None && tetra && metrics["actual_rank:team"].valid == 0 {
    fail("no complete leader frame")
  }
  let fits : Map[String, Json] = Map([])
  for k, tf in transforms {
    fits[k] = nullable(tf)
  }
  if similarity is Some(s) && @json.to_json(s.rigid) is Object(obj) {
    obj["scale"] = @json.to_json(s.scale)
    fits["sim3"] = Json::object(obj)
  }
  let results : Map[String, Json] = Map([])
  for k, s in metrics {
    results[k] = s.json()
  }
  let alignment : Json = {
    "direction": "estimate_to_reference",
    "fit_scope": if modes.is_empty() {
      "disabled"
    } else if cfg.fit_ns.is_empty() {
      "full_sequence_in_sample"
    } else {
      "configured_interval"
    },
    "rank_rtol": 1.0e-10,
    "fit_frames": if modes.is_empty() {
      0
    } else {
      train.length()
    },
    "fit_times_ns": @json.to_json(
      (if modes.is_empty() { [] } else { train }).map(f => f.t.to_string()),
    ),
    "transforms": @json.to_json(fits),
  }
  c.plots["window"] = [
    Some(
      (
        evals[0].t.to_double() / 1.0e9,
        evals[evals.length() - 1].t.to_double() / 1.0e9,
      ),
    ),
  ]
  let events = []
  let control : Map[String, Json] = Map([])
  let evaluated : Map[String, Array[Json]] = Map([])
  let ticks = evals.map(f => f.t)
  // Zooming in on a gap must not turn its duration into the nominal period.
  // Share the original evaluation cadence across all robots and diagnostics.
  let period_ns = evaluation_period(
    if segment_ns is None {
      ticks
    } else if ew is None {
      axis
    } else {
      axis.filter(t => inside(t, ew))
    },
  )
  for id in ids {
    let notes = []
    sync_advice(notes, "参考", sync["reference:" + id], tol)
    sync_advice(notes, "估计", sync["est:" + id], tol)
    evaluation_advice(notes, id, evals, metrics["raw:" + id].valid, span)
    evaluated[id] = notes
    let errors = c.plots["raw:" + id].map(p => p.map(q => q.1))
    events.append(events_for_period(ticks, errors, id, threshold_m, period_ns))
    control[id] = dynamics(
      evals,
      id,
      span,
      ticks,
      cfg.reference[0].frame == cfg.estimate[0].frame,
      period_ns~,
    )
  }
  let stability = team_review(
    events, evals, ids, cfg, span, threshold_m, c, control,
  )
  let summary : Json = {
    "stability": stability,
    "threshold_m": threshold_m,
    "events": @json.to_json(events),
    "control": @json.to_json(control),
    "schema_version": 1,
    "version": VERSION,
    "config": @json.to_json(cfg),
    "units": "m, ns, deg; shape diagnostics dimensionless",
    "frames": evals.length(),
    "evaluation_start_ns": evals[0].t.to_string(),
    "evaluation_last_ns": evals[evals.length() - 1].t.to_string(),
    "fallback_events": if segment_ns is Some(_) && !tr.fallback.is_empty() {
      ticks.filter(t => tr.fallback.contains(t)).length()
    } else {
      tr.fallback.length()
    },
    "complete": full,
    "alignment": alignment,
    "sync": @json.to_json(sync),
    "quality": quality_report(cfg, reference, estimate, evaluated),
    "metrics": @json.to_json(results),
    "peaks": @json.to_json(peaks),
    "repeats": @json.to_json(repeats),
    "warnings": @json.to_json(warnings),
    "leader_gaps": @json.to_json(gaps),
    "shapes": @json.to_json(shapes),
  }
  if segment_ns is Some((first, last)) && summary is Object(fields) {
    fields["segment_ns"] = @json.to_json([first.to_string(), last.to_string()])
  }
  { summary, alignment, metrics, transforms, plots: c.plots, }
}
