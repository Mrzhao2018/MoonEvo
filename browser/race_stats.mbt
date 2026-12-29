///|
// Cuts are half-open ranges on the selected reference axis, including
// frames where no algorithm has an estimate. Repeated cuts are empty bins.
priv struct RaceAxis {
  cuts : Array[Int32]
  length : Double
  unit : String
}

///|
// Keep boundary rounding consistent with k * length / bins for normal
// trajectories and avoid an overflowing product for very long paths.
fn race_fraction(x : Double, factor : Double, divisor : Double) -> Double {
  let product = x * factor
  if product.is_finite() {
    product / divisor
  } else {
    x / divisor * factor
  }
}

///|
fn race_axis(truth : Array[@e.Pose]) -> RaceAxis raise {
  let n = truth.length()
  guard n > 0 else { fail("empty comparison axis") }
  let bins = n.min(6)
  let distance = [0.0]
  for i in 1..<n {
    distance.push(distance[i - 1] + truth[i].p.sub(truth[i - 1].p).norm())
  }
  let total = distance[n - 1]
  guard total.is_finite() else {
    fail("reference travel exceeds numeric range")
  }
  let moving = total > 1.0e-9
  let length = if moving { total } else { n.to_double() }
  let cuts = [0]
  for i in 0..<n {
    let x = if moving { distance[i] } else { i.to_double() }
    let bin = race_fraction(x, bins.to_double(), length).to_int().min(bins - 1)
    while cuts.length() <= bin {
      cuts.push(i)
    }
  }
  cuts.push(n)
  { cuts, length, unit: if moving { "m" } else { "frames" }, }
}

///|
// Keep the CDF exact without a second copy of the floating-point series in
// the worker response. Null order reuses the metric's existing common indices.
fn race_distribution(
  values : Array[Double],
  common : Array[Int32],
) -> (Json, Json) {
  if values.is_empty() {
    return (@json.null, @json.null)
  }
  let order = Array::makei(values.length(), i => i)
  let frames = if values.is_sorted() {
    @json.null
  } else {
    order.sort_by_key(i => values[i])
    @json.to_json(order.map(i => common[i]))
  }
  let quantiles = Array::makei(5, q => {
    let pos = (values.length() - 1) * q
    let i = pos / 4
    let a = values[order[i]]
    if pos % 4 == 0 {
      a
    } else {
      a + (pos % 4).to_double() / 4.0 * (values[order[i + 1]] - a)
    }
  })
  (frames, @json.to_json(quantiles))
}

///|
fn race_metric(metric : Json, axis : RaceAxis) -> Json raise {
  guard metric is { "runs": Array(runs), "common_indices": indices, .. } &&
    !runs.is_empty() else {
    fail("invalid comparison metric")
  }
  let common : Array[Int32] = @json.from_json(indices)
  let scores = []
  let orders = []
  let quartiles = []
  let mut maximum = 0.0
  let series = []
  for run in runs {
    guard run
      is {
        "values": Array(values),
        "common": { "rmse": rmse, .. },
        "available": { "maximum": high, .. },
        ..
      } else {
      fail("invalid comparison run")
    }
    if high is Number(x, ..) {
      maximum = maximum.max(x)
    }
    scores.push(
      match rmse {
        Number(x, ..) => x
        Null if common.is_empty() => 0.0
        _ => fail("missing common RMSE")
      },
    )
    let shared = common.map(fn(i) raise {
      guard values[i] is Number(v, ..) else { fail("missing common value") }
      v
    })
    let (order, quartile) = race_distribution(shared, common)
    orders.push(order)
    quartiles.push(quartile)
    series.push(shared)
  }
  let ranked = Array::makei(runs.length(), i => i)
  ranked.sort_by_key(i => (scores[i], i))
  let worst = scores[ranked[ranked.length() - 1]]
  let sections = race_sections(axis, common, series)
  {
    "segments": @json.to_json(sections.segments),
    "max_rmse": sections.max_rmse,
    "maximum": maximum,
    "peak": sections.peak,
    "peak_value": sections.peak_value,
    "orders": @json.to_json(orders),
    "quartiles": @json.to_json(quartiles),
    "ranked": @json.to_json(ranked),
    "worst": worst,
    "gap": if common.is_empty() {
      @json.null
    } else {
      @json.to_json(worst - scores[ranked[0]])
    },
  }
}

///|
priv struct RaceSections {
  segments : Array[Json]
  max_rmse : Double
  peak : Int32
  peak_value : Double
}

///|
// Each row is indexed by the common sample offset. The view and exports
// need the original frame index, including gaps and the RPE leading offset.
fn race_sections(
  axis : RaceAxis,
  common : Array[Int32],
  series : Array[Array[Double]],
) -> RaceSections {
  let bins = axis.cuts.length() - 1
  let edge = fn(k : Int32) {
    race_fraction(k.to_double(), axis.length, bins.to_double())
  }
  let segments : Array[Json] = []
  let mut offset = 0
  let mut peak = -1
  let mut peak_value = -1.0
  let mut max_rmse = 0.0
  for k in 0..<bins {
    let first = axis.cuts[k]
    let end = axis.cuts[k + 1]
    let start = offset
    let mut high = -1.0
    let mut at = -1
    while offset < common.length() && common[offset] < end {
      for row in series {
        if row[offset] > high {
          high = row[offset]
          at = common[offset]
        }
      }
      offset += 1
    }
    if high > peak_value {
      peak = at
      peak_value = high
    }
    let count = offset - start
    let rmse = series.map(row => {
      match @e.stats(row[start:offset].to_owned(), count).rmse {
        Some(v) => {
          max_rmse = max_rmse.max(v)
          @json.to_json(v)
        }
        None => @json.null
      }
    })
    segments.push({
      "start": edge(k),
      "end": edge(k + 1),
      "unit": axis.unit,
      "first": if first < end {
        @json.to_json(first)
      } else {
        @json.null
      },
      "count": count,
      "peak": if at >= 0 {
        @json.to_json(at)
      } else {
        @json.null
      },
      "max": if at >= 0 {
        @json.to_json(high)
      } else {
        @json.null
      },
      "rmse": @json.to_json(rmse),
    })
  }
  { segments, max_rmse, peak, peak_value: peak_value.max(0.0), }
}

///|
// Keep Studio-specific display data separate from the portable CLI report.
fn race_stats(report : Json, truth : Array[@e.Pose]) -> Json raise {
  guard report is { "metrics": Object(metrics), .. } else {
    fail("missing comparison metrics")
  }
  let axis = race_axis(truth)
  let data : Map[String, Json] = Map([])
  for key, metric in metrics {
    data[key] = race_metric(metric, axis)
  }
  @json.to_json(data)
}
