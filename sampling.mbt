///|
/// Use integer nanoseconds for the inclusive three-period boundary.
fn cadence_limit(period : Int64) -> Int64 {
  if period > @int64.MAX_VALUE / 3L {
    @int64.MAX_VALUE
  } else {
    period * 3L
  }
}

///|
/// Call only after both frames have a valid pair for this robot.
fn motion_continuous(p : Frame, f : Frame, id : String, limit : Int64) -> Bool {
  within(p.t, f.t, limit) &&
  within(p.x[id].t, f.x[id].t, limit) &&
  within(p.y[id].t, f.y[id].t, limit)
}

///|
priv struct MotionWindow {
  planned : Array[V]
  est : Array[V]
  indices : Array[Int32]
  info : Json
  exact : Bool
}

///|
/// Resample positions only for motion diagnostics. Never interpolate over
/// missing matched frames or outside the overlap of the two time domains.
fn motion_window(
  frames : Array[Frame],
  id : String,
  span : Int64,
  period : Int64,
  same_frame : Bool,
) -> MotionWindow {
  let n = frames.length()
  let limit = cadence_limit(period)
  let mut run = 0
  let mut begin = 0
  let mut size = 0
  let mut paired = 0
  let mut segments = 0
  let mut skew = 0L
  let mut exact = true
  for i, f in frames {
    if !complete(f, [id], span) {
      run = 0
      continue
    }
    paired += 1
    let r = f.y[id].t
    let x = f.x[id].t
    if gap(r, x) is Some(s) && s > skew {
      skew = s
    }
    if r != f.t ||
      x != f.t ||
      (i > 0 && gap(f.t, frames[i - 1].t) != Some(period)) {
      exact = false
    }
    if run > 0 && !motion_continuous(frames[i - 1], f, id, limit) {
      run = 0
    }
    if run == 0 {
      segments += 1
    }
    run += 1
    if run > size {
      begin = i + 1 - run
      size = run
    }
  }
  let planned = []
  let est = []
  let indices = []
  let uniform = exact && paired == n
  let mut mode = if !same_frame {
    "frame_mismatch"
  } else if size < 2 || period <= 0L {
    "insufficient"
  } else if uniform {
    "uniform"
  } else {
    "resampled"
  }
  if same_frame && size >= 2 && period > 0L {
    let last = begin + size - 1
    let r0 = frames[begin].y[id].t
    let x0 = frames[begin].x[id].t
    let rn = frames[last].y[id].t
    let xn = frames[last].x[id].t
    let mut t = if r0 > x0 { r0 } else { x0 }
    let stop = if rn < xn { rn } else { xn }
    let mut a = begin
    let mut b = begin
    let mut cursor = begin
    while t <= stop {
      while a < last && frames[a].y[id].t < t {
        a += 1
      }
      while b < last && frames[b].x[id].t < t {
        b += 1
      }
      let sample = fn(j : Int32, measured : Bool) {
        let read = fn(k : Int32) {
          if measured {
            frames[k].x[id]
          } else {
            frames[k].y[id]
          }
        }
        let q = read(j)
        if q.t == t {
          return q.p
        }
        let p = read(j - 1)
        let w = (t - p.t).to_double() / (q.t - p.t).to_double()
        p.p.scale(1.0 - w).add(q.p.scale(w))
      }
      planned.push(sample(a, false))
      est.push(sample(b, true))
      while cursor < last && frames[cursor + 1].t <= t {
        cursor += 1
      }
      if cursor < last &&
        gap(frames[cursor + 1].t, t).unwrap_or(@int64.MAX_VALUE) <
        gap(frames[cursor].t, t).unwrap_or(@int64.MAX_VALUE) {
        cursor += 1
      }
      indices.push(cursor)
      if t > @int64.MAX_VALUE - period {
        break
      }
      t += period
    }
    if planned.length() < 2 {
      mode = "insufficient"
    }
  }
  let info : Json = {
    "method": mode,
    "paired": paired,
    "frames": n,
    "segments": segments,
    "period_ns": period.to_string(),
    "max_skew_ns": skew.to_string(),
    "grid_count": planned.length(),
    "segment_frames": size,
    "first": if size > 0 {
      @json.to_json(begin)
    } else {
      @json.null
    },
    "last": if size > 0 {
      @json.to_json(begin + size - 1)
    } else {
      @json.null
    },
  }
  { planned, est, indices, info, exact: uniform, }
}
