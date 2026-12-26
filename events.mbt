///|
/// Validate one evaluation axis and take the lower median interval. With
/// fewer than two ticks there are no consecutive samples to classify.
fn evaluation_period(times : Array[Int64]) -> Int64 raise {
  let steps = []
  for i in 1..<times.length() {
    let t = times[i]
    guard t > times[i - 1] && within(t, times[i - 1], @int64.MAX_VALUE) else {
      fail("invalid event timeline")
    }
    steps.push(t - times[i - 1])
  }
  steps.sort()
  if steps.is_empty() {
    0L
  } else {
    steps[(steps.length() - 1) / 2]
  }
}

///|
/// Thresholds and peak ties have a 1e-12 m numerical tolerance.
/// Consecutive raw position errors strictly above the threshold, or unavailable
/// observations. Missing observations interrupt a breach without confirming recovery.
pub fn detect_events(
  times : Array[Int64],
  errors : Array[Double?],
  id : String,
  threshold_m~ : Double,
) -> Array[Json] raise {
  guard threshold_m.is_finite() &&
    threshold_m > 0 &&
    times.length() == errors.length() else {
    fail("invalid event threshold or sample count")
  }
  events_for_period(times, errors, id, threshold_m, evaluation_period(times))
}

///|
/// The caller supplies a validated axis (or a contiguous slice of it), one
/// error per tick and a positive threshold.
fn events_for_period(
  times : Array[Int64],
  errors : Array[Double?],
  id : String,
  threshold_m : Double,
  period : Int64,
) -> Array[Json] raise {
  for error in errors {
    if error is Some(x) && (!x.is_finite() || x < 0) {
      fail("invalid position error")
    }
  }
  let limit = cadence_limit(period)
  let gap = fn(i : Int32) { i > 0 && times[i] - times[i - 1] > limit }
  let state = fn(i : Int32) {
    match errors[i] {
      None => "missing"
      Some(x) => if x > threshold_m + 1.0e-12 { "tracking" } else { "" }
    }
  }
  let out : Array[Json] = []
  let mut i = 0
  while i < times.length() {
    let kind = state(i)
    if kind == "" {
      i += 1
      continue
    }
    let first = i
    let mut peak = i
    i += 1
    while i < times.length() && !gap(i) && state(i) == kind {
      if errors[i] is Some(x) && x > errors[peak].unwrap() + 1.0e-12 {
        peak = i
      }
      i += 1
    }
    let end = if i == times.length() {
      "open"
    } else if gap(i) {
      "gap"
    } else if kind == "missing" {
      "observed"
    } else if state(i) == "missing" {
      "unavailable"
    } else {
      "recovered"
    }
    let confirmed = end == "observed" || end == "recovered"
    let last = if confirmed { i } else { i - 1 }
    out.push({
      "id": id,
      "kind": kind,
      "end": end,
      "first": first,
      "last": i - 1,
      "peak": peak,
      "first_ns": times[first].to_string(),
      "last_ns": times[i - 1].to_string(),
      "peak_ns": times[peak].to_string(),
      "peak_m": nullable_score(errors[peak]),
      "return_ns": if confirmed {
        Json::string(times[i].to_string())
      } else {
        @json.null
      },
      "duration_s": (times[last] - times[first])
      .reinterpret_as_uint64()
      .to_double() /
      1.0e9,
    })
  }
  out
}

///|
pub fn event_threshold(text : String) -> Double raise {
  let value = if text == "" { 0.1 } else { @string.parse_double(text) }
  guard value.is_finite() && value > 0.0 else {
    fail("expected positive event threshold (m)")
  }
  value
}
