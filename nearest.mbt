///|
/// Pair the shorter sequence against independent nearest neighbours, as in
/// evo's trajectory association. The query axis stays strictly increasing
/// even when a pose on the other side is used more than once.
fn evo_pairs(
  reference : Array[Pose],
  estimate : Array[Pose],
  tolerance : Int64,
) -> (Array[Int64], Sync, Sync) raise {
  guard tolerance >= 0L && !reference.is_empty() && !estimate.is_empty() else {
    fail("empty input or negative tolerance")
  }
  for stream in [reference, estimate] {
    for i in 1..<stream.length() {
      if stream[i].t <= stream[i - 1].t {
        fail("bad stream order")
      }
    }
  }
  let query_ref = reference.length() < estimate.length()
  let query = if query_ref { reference } else { estimate }
  let candidates = if query_ref { estimate } else { reference }
  let ticks = []
  let query_rows = []
  let other_rows = []
  let errors = []
  let used = Array::make(candidates.length(), false)
  let kept = Array::make(query.length(), false)
  let mut j = 0
  let mut reused = 0
  let mut before = 0
  let mut after = 0
  for i, p in query {
    while j + 1 < candidates.length() && candidates[j + 1].t <= p.t {
      j += 1
    }
    let mut closest = j
    if j + 1 < candidates.length() &&
      gap(p.t, candidates[j + 1].t) is Some(right) {
      if gap(p.t, candidates[j].t) is Some(left) {
        if right < left {
          closest = j + 1
        }
      } else {
        closest = j + 1
      }
    }
    if gap(p.t, candidates[closest].t) is Some(dt) && dt <= tolerance {
      if used[closest] {
        reused += 1
      }
      used[closest] = true
      kept[i] = true
      ticks.push(p.t)
      query_rows.push(Some(p))
      other_rows.push(Some(candidates[closest]))
      errors.push(dt.to_double())
    } else if p.t < candidates[0].t {
      // An out-of-range query can still match an endpoint within tolerance.
      // Classify only failed queries, before filtering the evaluation axis.
      before += 1
    } else if p.t > candidates[candidates.length() - 1].t {
      after += 1
    }
  }
  let count = ticks.length()
  let unmatched = query.length() - count
  let side = fn(is_query : Bool) -> Sync {
    let stream = if is_query { query } else { candidates }
    let keep = if is_query { kept } else { used }
    let dropped : Array[Json] = []
    let mut normalized = 0
    for i, p in stream {
      if p.normalized {
        normalized += 1
      }
      if !keep[i] {
        dropped.push({
          "line": p.line,
          "source": p.source,
          "reason": "unpaired",
        })
      }
    }
    let diagnostics : Json = {
      "method": "evo_nearest",
      "query": is_query,
      "input": stream.length(),
      "matched": count,
      "match_rate": count.to_double() / query.length().to_double(),
      "unmatched_axis": unmatched,
      "unmatched_by_range": {
        "before": before,
        "inside": unmatched - before - after,
        "after": after,
      },
      "reused": if is_query {
        0
      } else {
        reused
      },
      "normalized": normalized,
      "dropped": @json.to_json(dropped),
      "absolute_dt_ns": stats(
        if is_query {
          Array::make(count, 0.0)
        } else {
          errors
        },
        query.length(),
      ).json(),
    }
    { poses: if is_query { query_rows } else { other_rows }, diagnostics, }
  }
  (ticks, side(query_ref), side(!query_ref))
}
