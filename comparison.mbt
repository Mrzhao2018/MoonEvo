///|
priv struct Run {
  label : String
  contract : String
  series : Map[String, Map[Int64, Double]]
  ticks : Map[String, Array[Int64]]
  rejected : Map[String, Map[String, Int32]]
}

///|
fn load_run(label : String, summary : Json, csv : String) -> Run raise {
  guard summary is Object(obj) &&
    obj.get("config") is Some(j) &&
    obj.get("schema_version") == Some(Json::number(1)) else {
    fail("unknown report schema")
  }
  let cfg = decode(j.stringify())
  let sources = fn(group : Array[Input]) {
    group.map(x => [x.frame, x.clock, x.source])
  }
  // Pairing options live outside Config. Counts and dropped rows vary per run.
  let policy : Json = match obj.get("sync") {
    Some(Object(sync)) => {
      guard sync.get("reference:" + cfg.anchor) is Some(Object(diag)) else {
        fail("missing reference sync diagnostics")
      }
      match diag.get("method") {
        None => Json::string("ordered")
        Some(String("bounded_slerp")) => {
          guard diag.get("max_gap_ns") is Some(String(bound)) && ns(bound) > 0L else {
            fail("invalid interpolation bound")
          }
          { "bounded_slerp": bound }
        }
        Some(String("evo_nearest")) => {
          guard diag.get("query") is Some(query) &&
            (query == @json.to_json(true) || query == @json.to_json(false)) else {
            fail("missing evo query side")
          }
          { "evo_reference_query": query }
        }
        _ => fail("unknown comparison sync method")
      }
    }
    None => @json.null
    _ => fail("invalid sync diagnostics")
  }
  let meta : Json = {
    "sync_policy": policy,
    "reference": @json.to_json(sources(cfg.reference)),
    "estimate": @json.to_json(sources(cfg.estimate)),
    "anchor": cfg.anchor,
    "leaders": @json.to_json(cfg.leaders),
    "template": @json.to_json(cfg.template),
    "tolerance": cfg.tolerance_ns,
    "span": cfg.max_span_ns,
  }
  let series : Map[String, Map[Int64, Double]] = Map([])
  let ticks : Map[String, Array[Int64]] = Map([])
  let rejected : Map[String, Map[String, Int32]] = Map([])
  let mut header = true
  for row in document_text(csv).split("\n") {
    if row.trim().is_empty() {
      continue
    }
    if header {
      if !row.has_prefix("t_ns,id,metric,value,valid,reason,") {
        fail("bad samples header")
      }
      header = false
      continue
    }
    let f = row.split(",").to_array()
    if f.length() != 9 {
      fail("invalid sample row")
    }
    if f[2] != "raw" &&
      f[2] != "holdout" &&
      f[2] != "relative_position_m" &&
      f[2] != "relative_rotation_deg" {
      continue
    }
    let k = f[2].to_owned() + ":" + f[1].to_owned()
    let values = series.get_or_init(k, fn() { Map([]) })
    let t = ns(f[0].to_owned())
    let axis = ticks.get_or_init(k, fn() { [] })
    if !axis.is_empty() && axis[axis.length() - 1] >= t {
      fail("unordered comparison samples")
    }
    axis.push(t)
    let counts = rejected.get_or_init(k, fn() { Map([]) })
    if f[4] == "0" {
      let reason = f[5].to_owned()
      counts[reason] = counts.get_or_default(reason, 0) + 1
      continue
    }
    let v = @string.parse_double(f[3])
    if f[4] != "1" ||
      values.contains(t) ||
      !v.is_finite() ||
      v < 0 ||
      v > 1.0e145 {
      fail("invalid comparison sample")
    }
    values[t] = v
  }
  // Validate each run independently before intersecting evaluation windows.
  guard obj.get("metrics") is Some(Object(metrics)) &&
    ticks.get("raw:" + cfg.anchor) is Some(axis) &&
    obj.get("frames") == Some(@json.to_json(axis.length())) else {
    fail("missing or incomplete comparison samples")
  }
  // These are the first and last evaluated ticks, not the half-open config
  // bounds. Older compact summaries did not retain them.
  for
    (key, t) in [
      ("evaluation_start_ns", axis[0]),
      ("evaluation_last_ns", axis[axis.length() - 1]),
    ] {
    if obj.get(key) is Some(value) {
      guard value is String(s) && ns(s) == t else {
        fail("sample timestamps disagree with summary: " + key)
      }
    }
  }
  let mut expected = 0
  for k, metric in metrics {
    if !k.has_prefix("raw:") &&
      !k.has_prefix("holdout:") &&
      !k.has_prefix("relative_position_m:") &&
      !k.has_prefix("relative_rotation_deg:") {
      continue
    }
    if ["raw:team", "raw:leaders", "raw:followers"].contains(k) {
      continue
    }
    expected += 1
    guard metric is Object(m) &&
      series.get(k) is Some(values) &&
      ticks[k] == axis &&
      m.get("total") == Some(@json.to_json(axis.length())) &&
      m.get("valid") == Some(@json.to_json(values.length())) else {
      fail("incomplete or inconsistent samples for " + k)
    }
    if !values.is_empty() {
      guard m.get("rmse") is Some(j) else { fail("missing RMSE for " + k) }
      let expected_rmse : Double = @json.from_json(j)
      let mut sum = 0.0
      for _, v in values {
        sum += v * v
      }
      let actual = (sum / values.length().to_double()).sqrt()
      if (actual - expected_rmse).abs() > 1.0e-9 * (1.0 + actual) {
        fail("sample RMSE disagrees with summary for " + k)
      }
    }
  }
  if expected != series.length() {
    fail("unexpected comparison series")
  }
  { label, contract: meta.stringify(), series, ticks, rejected, }
}

///|
/// Maximal runs on the union of observed ticks. Never infer a sampling rate.
fn common_segments(axis : Array[Int64], common : Array[Int64]) -> Array[Json] {
  let parts : Array[Json] = []
  let mut j = 0
  let mut start = 0
  for t in axis {
    if j < common.length() && t == common[j] {
      j += 1
    } else if j > start {
      parts.push({
        "first_ns": common[start].to_string(),
        "last_ns": common[j - 1].to_string(),
        "frames": j - start,
      })
      start = j
    }
  }
  if j > start {
    parts.push({
      "first_ns": common[start].to_string(),
      "last_ns": common[j - 1].to_string(),
      "frames": j - start,
    })
  }
  parts
}

///|
fn nullable_score(value : Double?) -> Json {
  match value {
    Some(x) => @json.to_json(x)
    None => @json.null
  }
}

///|
priv struct Aggregate {
  mut groups : Int32
  mut samples : Int32
  mut mean_squares : Double
  mut squares : Double
}

///|
fn Aggregate::json(a : Aggregate) -> Json {
  {
    "series": a.groups,
    "samples": a.samples,
    "equal_series": if a.groups == 0 {
      @json.null
    } else {
      @json.to_json((a.mean_squares / a.groups.to_double()).sqrt())
    },
    "equal_samples": if a.samples == 0 {
      @json.null
    } else {
      @json.to_json((a.squares / a.samples.to_double()).sqrt())
    },
  }
}

///|
/// Compare (label, summary, samples CSV) triples using per-series intersections.
pub fn compare_reports(inputs : Array[(String, Json, String)]) -> Json raise {
  if inputs.length() < 2 {
    fail("need at least two reports")
  }
  let runs = []
  for (label, summary, csv) in inputs {
    runs.push(load_run(label, summary, csv))
  }
  let base = runs[0]
  let required = fn(run : Run) {
    let ids = run.series
      .keys()
      .filter(k => !k.has_prefix("relative_"))
      .to_array()
    ids.sort()
    ids
  }
  let ids = required(base)
  // Reports from before v0.3 may have no directed pose metrics.
  let keys = base.series
    .keys()
    .filter(k => runs.iter().all(r => r.series.contains(k)))
    .to_array()
  keys.sort()
  for run in runs {
    if run.contract != base.contract || required(run) != ids {
      fail("incompatible sources, timing, template or IDs")
    }
  }
  let aggregates : Map[String, Array[Aggregate]] = Map([])
  let rows : Array[Json] = []
  let pair_rows : Array[Json] = []
  for key in keys {
    let is_pair = key.has_prefix("relative_")
    if is_pair && runs.iter().all(r => r.series[key].is_empty()) {
      continue
    }
    let angular = key.has_prefix("relative_rotation_deg:")
    let mode = key.split(":").to_array()[0].to_owned()
    let totals = aggregates.get_or_init(mode, fn() {
      runs.map(_ => Aggregate::{
        groups: 0,
        samples: 0,
        mean_squares: 0.0,
        squares: 0.0,
      })
    })
    let times = base.series[key]
      .keys()
      .filter(t => runs.iter().all(r => r.series[key].contains(t)))
      .to_array()
    times.sort()
    let union : Map[Int64, Bool] = Map([])
    for run in runs {
      for t in run.ticks[key] {
        union[t] = true
      }
    }
    let axis = union.keys().to_array()
    axis.sort()
    let values : Array[Json] = []
    for i, r in runs {
      let samples = times.map(t => r.series[key][t])
      let score = stats(samples, times.length())
      if score.rmse is Some(value) {
        let acc = totals[i]
        acc.groups += 1
        acc.samples += samples.length()
        acc.mean_squares += value * value
        acc.squares += value * value * samples.length().to_double()
      }
      let ticks = r.ticks[key]
      let mut longest = 0
      let mut streak = 0
      for t in ticks {
        if r.series[key].contains(t) {
          streak = 0
        } else {
          streak += 1
          if streak > longest {
            longest = streak
          }
        }
      }
      let available = r.series[key].length()
      values.push({
        "total": ticks.length(),
        "invalid": ticks.length() - available,
        "invalid_reasons": @json.to_json(r.rejected[key]),
        "longest_invalid_frames": longest,
        "coverage": available.to_double() / ticks.length().to_double(),
        "common_fraction": if available == 0 {
          @json.null
        } else {
          @json.to_json(times.length().to_double() / available.to_double())
        },
        "available": r.series[key].length(),
        "rmse_m": if angular {
          @json.null
        } else {
          nullable_score(score.rmse)
        },
        "rmse": nullable_score(score.rmse),
      })
    }
    let dest = if is_pair { pair_rows } else { rows }
    dest.push({
      "unit": if angular {
        Json::string("deg")
      } else {
        Json::string("m")
      },
      "metric": key,
      "union_frames": axis.length(),
      "common_segments": @json.to_json(common_segments(axis, times)),
      "common": times.length(),
      "times_ns": @json.to_json(times.map(t => t.to_string())),
      "runs": @json.to_json(values),
    })
  }
  if rows.is_empty() {
    fail("no tracking metrics")
  }
  let groups : Map[String, Json] = Map([])
  for mode, totals in aggregates {
    groups[mode] = @json.to_json(totals.map(a => a.json()))
  }
  let summary : Json = {
    "pair_rows": @json.to_json(pair_rows),
    "aggregates": @json.to_json(groups),
    "schema_version": 1,
    "labels": @json.to_json(runs.map(r => r.label)),
    "rows": @json.to_json(rows),
  }
  summary
}
