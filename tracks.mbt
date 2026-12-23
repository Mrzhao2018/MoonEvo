///|
/// Compare independent estimates of one reference. Match on its original
/// timeline before slicing windows. Pose times must already include offsets.
pub fn compare_tracks(
  reference : Array[Pose],
  estimates : Array[(String, Array[Pose])],
  alignment~ : String = "se3",
  step~ : Int32 = 1,
  tolerance_ns~ : Int64 = 0L,
  interpolate_ns? : Int64,
  fit_ns~ : Array[String] = [],
  eval_ns~ : Array[String] = [],
  on_position? : (Int32, V?) -> Unit,
) -> Json raise {
  guard !reference.is_empty() &&
    estimates.length() >= 2 &&
    step > 0 &&
    ["none", "se3", "sim3"].contains(alignment) &&
    tolerance_ns >= 0L &&
    (interpolate_ns is None || tolerance_ns == 0L) else {
    fail("need a reference, two estimates, positive step and one sync policy")
  }
  let fw = interval(fit_ns)
  let ew = interval(eval_ns)
  let axis = reference.map(p => p.t)
  let columns = []
  let labels = []
  for (name, stream) in estimates {
    guard !name.trim().is_empty() &&
      !labels.contains(name) &&
      !stream.is_empty() else {
      fail("empty track or invalid/duplicate label")
    }
    labels.push(name)
    let matched = match interpolate_ns {
      Some(bound) => interpolate(axis, stream, bound)
      None => associate(axis, stream, tolerance_ns)
    }
    columns.push(matched.poses)
  }
  let train = []
  let evaluation = []
  for i, t in axis {
    if inside(t, ew) {
      evaluation.push(i)
    }
    if alignment != "none" &&
      inside(t, fw) &&
      columns.iter().all(col => col[i] is Some(_)) {
      train.push(i)
    }
  }
  guard !evaluation.is_empty() else { fail("empty evaluation") }
  let target = train.map(i => reference[i].p)
  let transforms : Array[Json] = []
  let series : Map[String, Array[Array[Double?]]] = Map([])
  for j, col in columns {
    let tf = if alignment == "none" {
      None
    } else {
      let source = train.map(i => col[i].unwrap().p)
      let fitted = if alignment == "se3" {
        fit(source, target).map(rigid => Similarity::{ scale: 1.0, rigid, })
      } else {
        fit_similarity(source, target)
      }
      guard fitted is Some(transform) else {
        fail("insufficient or degenerate common fit for " + labels[j])
      }
      Some(transform)
    }
    transforms.push(
      match tf {
        None => @json.null
        Some(t) => { "scale": t.scale, "rigid": @json.to_json(t.rigid) }
      },
    )
    let add = fn(key : String) {
      let values : Array[Double?] = Array::make(evaluation.length(), None)
      series.get_or_init(key, fn() { [] }).push(values)
      values
    }
    let raw = add("raw_m")
    let angle = add("raw_deg")
    let aligned = if tf is Some(_) {
      Some((add("ape_m"), add("ape_deg")))
    } else {
      None
    }
    let relative = add("rpe_m")
    let turn = add("rpe_deg")
    let scaled = if alignment == "sim3" {
      Some(add("scaled_rpe_m"))
    } else {
      None
    }
    let mut streak = 0
    for k, i in evaluation {
      if on_position is Some(visit) {
        visit(
          j,
          col[i].map(p => if tf is Some(t) { t.apply(p.p) } else { p.p }),
        )
      }
      guard col[i] is Some(x) else {
        streak = 0
        continue
      }
      streak += 1
      let y = reference[i]
      raw[k] = Some(x.p.sub(y.p).norm())
      angle[k] = rotation_error_deg(y, x)
      if tf is Some(t) && aligned is Some((pos, rot)) {
        let corrected = t.pose(x)
        pos[k] = Some(corrected.p.sub(y.p).norm())
        rot[k] = rotation_error_deg(y, corrected)
      }
      if streak > step {
        let a = reference[i - step]
        let b = col[i - step].unwrap()
        relative[k] = rpe(a, y, b, x)
        turn[k] = rotation_rpe_deg(a, y, b, x)
        if scaled is Some(values) && tf is Some(t) {
          // Global rotation and translation cancel in body-frame deltas.
          values[k] = rpe(a, y, { ..b, p: v(0, 0, 0), }, {
            ..x,
            p: x.p.sub(b.p).scale(t.scale),
          })
        }
      }
    }
  }
  let metrics : Map[String, Json] = Map([])
  for key, rows in series {
    let offset = if key.contains("rpe") {
      step.min(evaluation.length())
    } else {
      0
    }
    let common = []
    for i in offset..<evaluation.length() {
      if rows.iter().all(row => row[i] is Some(_)) {
        common.push(i)
      }
    }
    let runs : Array[Json] = []
    let total = evaluation.length() - offset
    for j, row in rows {
      let own = []
      for entry in row {
        if entry is Some(value) {
          guard value.is_finite() else { fail("nonfinite comparison value") }
          own.push(value)
        }
      }
      let shared = common.map(i => row[i].unwrap())
      runs.push({
        "label": labels[j],
        "available": stats(own, total).json(),
        "coverage": if total == 0 {
          @json.null
        } else {
          @json.to_json(own.length().to_double() / total.to_double())
        },
        "common": stats(shared, common.length()).json(),
        "values": @json.to_json(row.map(x => nullable(x))),
      })
    }
    metrics[key] = {
      "unit": if key.has_suffix("_deg") {
        "deg"
      } else {
        "m"
      },
      "common_indices": @json.to_json(common),
      "runs": @json.to_json(runs),
    }
  }
  {
    "schema_version": 1,
    "version": VERSION,
    "alignment": alignment,
    "step": step,
    "tolerance_ns": tolerance_ns.to_string(),
    "interpolate_ns": nullable(interpolate_ns.map(t => t.to_string())),
    "labels": @json.to_json(labels),
    "transforms": @json.to_json(transforms),
    "fit_times_ns": @json.to_json(train.map(i => axis[i].to_string())),
    "times_ns": @json.to_json(evaluation.map(i => axis[i].to_string())),
    "metrics": @json.to_json(metrics),
  }
}
