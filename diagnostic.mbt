///|
/// Describe the pattern at a peak, without inferring a controller fault.
fn evidence(
  f : Frame,
  ids : Array[String],
  cfg : Config,
  span : Int64,
  threshold : Double,
  rank_loss : Bool,
) -> Json {
  if cfg.reference[0].frame != cfg.estimate[0].frame {
    return { "pattern": "frame_mismatch" }
  }
  if !complete(f, ids, span) {
    return { "pattern": "incomplete" }
  }
  let errors = ids.map(id => f.x[id].p.sub(f.y[id].p))
  let mut sum = v(0, 0, 0)
  let mut count = 0
  let mut leader = false
  for i, d in errors {
    sum = sum.add(d)
    if d.norm() > threshold + 1.0e-12 {
      count += 1
      leader = cfg.leaders.contains(ids[i])
    }
  }
  let mean = sum.scale(1.0 / ids.length().to_double())
  let mut sq = 0.0
  for d in errors {
    let r = d.sub(mean)
    sq += r.dot(r)
  }
  let rms = (sq / ids.length().to_double()).sqrt()
  let pattern = if ids.length() == 1 {
    "tracking"
  } else if rank_loss {
    "rank_loss"
  } else if count == 1 {
    if leader {
      "leader"
    } else {
      "isolated"
    }
  } else if count == ids.length() && rms <= threshold * 0.25 + 1.0e-12 {
    "common_shift"
  } else {
    "relative_change"
  }
  {
    "pattern": pattern,
    "affected": count,
    "mean_offset_m": mean.norm(),
    "centered_rmse_m": rms,
  }
}

///|
fn team_review(
  events : Array[Json],
  evals : Array[Frame],
  ids : Array[String],
  cfg : Config,
  span : Int64,
  threshold : Double,
  c : Collector,
  control : Map[String, Json],
) -> Json raise {
  let cache : Map[Int32, Json] = Map([])
  for event in events {
    guard event is Object(m) &&
      m["peak_ns"] is String(t) &&
      m["id"] is String(id) else {
      fail("bad event")
    }
    // Peaks use exact axis ticks. Search the sorted axis only for events.
    let tick = ns(t)
    let mut i = 0
    let mut end = evals.length()
    while i < end {
      let mid = i + (end - i) / 2
      if evals[mid].t < tick {
        i = mid + 1
      } else {
        end = mid
      }
    }
    guard i < evals.length() && evals[i].t == tick else {
      fail("unknown peak time")
    }
    if m["kind"] == Json::string("missing") {
      m["evidence"] = {
        "pattern": if cfg.leaders.contains(id) {
          "leader_missing"
        } else {
          "missing"
        },
      }
    } else {
      let timing : Map[String, Json] = Map([])
      if control[id] is Object(d) && d["axes"] is Object(axes) {
        for axis, a in axes {
          if a is Object(info) && info["lag"] is Object(lag) {
            let start : Int32 = @json.from_json(lag["from"])
            let finish : Int32 = @json.from_json(lag["to"])
            let shift : Double = @json.from_json(lag["seconds"])
            if i >= start && i <= finish && shift.abs() > 1.0e-9 {
              timing[axis] = lag["seconds"]
            }
          }
        }
      }
      m["timing_hint_s"] = @json.to_json(timing)
      m["evidence"] = cache.get_or_init(i, fn() {
        let loss = c.plots.get("actual_rank") is Some(a) &&
          c.plots.get("target_rank") is Some(b) &&
          a[i] is Some(actual) &&
          b[i] is Some(target) &&
          actual.1 < target.1
        evidence(evals[i], ids, cfg, span, threshold, loss)
      })
    }
  }
  let mut sq = 0.0
  let mut count = 0
  let mut total = 0
  for key, bucket in c.data {
    if key.has_prefix("distance_abs:") {
      total += bucket.total
      for x in bucket.values {
        sq += x * x
        count += 1
      }
    }
  }
  {
    "pair_rmse_m": if count == 0 {
      @json.null
    } else {
      @json.to_json((sq / count.to_double()).sqrt())
    },
    "valid": count,
    "total": total,
  }
}
