///|
/// Studio and the published report consume the same findings. Keep the
/// observation separate from the suggested action, which is never applied.
fn quality_note(
  scope : String,
  code : String,
  evidence : String,
  suggestion : String,
  level~ : String = "warning",
) -> Json {
  {
    "code": code,
    "level": level,
    "scope": scope,
    "evidence": evidence,
    "suggestion": suggestion,
  }
}

///|
/// Decimal nonnegative ns, including durations wider than Int64. Insert the
/// decimal point directly so even a 1 ns difference survives formatting.
fn advice_duration(ns : String) -> String {
  let n = ns.length()
  if n <= 3 {
    return ns + " ns"
  }
  let (places, unit) = if n > 9 {
    (9, "s")
  } else if n > 6 {
    (6, "ms")
  } else {
    (3, "µs")
  }
  let split = n - places
  let whole = ns[:split]
  let tail = ns[split:].trim_end(chars="0")
  if tail.is_empty() {
    "\{whole} \{unit}"
  } else {
    "\{whole}.\{tail} \{unit}"
  }
}

///|
fn axis_advice(notes : Array[Json], side : String, axis : Json) -> Unit {
  match axis {
    { "count": 0, .. } =>
      notes.push(
        quality_note(
          "input",
          if side == "参考" {
            "missing_reference"
          } else {
            "missing_estimate"
          },
          "缺少\{side}轨迹。",
          "核对两侧文件中的成员编号，确认该成员有采样记录。",
        ),
      )
    { "monotonic": false, .. } =>
      notes.push(
        quality_note(
          "input",
          "invalid_order",
          "\{side}时间戳重复或倒序。",
          "检查原始记录的顺序、时间单位和时钟重置点。",
        ),
      )
    { "long_gaps": Number(n, ..), "max_gap_ns": String(dt), .. } if n > 0.0 =>
      notes.push(
        quality_note(
          "input",
          "long_gaps",
          "\{side}轨迹有 \{n.to_int()} 处长间隔，最长 \{advice_duration(dt)}。",
          "先核对关键帧选择和采样频率。若预期等间隔采样，请检查原始日志是否断流。",
        ),
      )
    _ => ()
  }
}

///|
/// The sync audit covers the full association axis, including queries
/// omitted from evo's returned axis. Both sides record the same query losses.
fn sync_advice(
  notes : Array[Json],
  side : String,
  sync : Json,
  tolerance : Int64,
) -> Unit {
  match sync {
    {
      "method": "evo_nearest",
      "query": true,
      "unmatched_axis": Number(n, ..),
      "input": Number(total, ..),
      "unmatched_by_range": {
        "before": Number(before, ..),
        "inside": Number(inside, ..),
        "after": Number(after, ..),
        ..
      },
      ..
    } if n > 0.0 => {
      let other = if side == "估计" { "参考" } else { "估计" }
      let parts = []
      if before > 0.0 {
        parts.push("早于\{other}起点 \{before.to_int()} 个")
      }
      if inside > 0.0 {
        parts.push("在\{other}时间范围内 \{inside.to_int()} 个")
      }
      if after > 0.0 {
        parts.push("晚于\{other}终点 \{after.to_int()} 个")
      }
      let detail = parts.join("，")
      let action = if inside == 0.0 {
        "核对两侧采集起止时间和时钟偏移。"
      } else if before + after == 0.0 {
        "核对未匹配时刻附近的\{other}采样间隔与配对容差。"
      } else {
        "核对两侧采集起止时间，再检查范围内的\{other}采样间隔与配对容差。"
      }
      notes.push(
        quality_note(
          "sync",
          "evo_unmatched",
          "evo 近邻在 \{total.to_int()} 个\{side}查询中有 \{n.to_int()} 个未匹配。\{detail}。",
          "评估轴只保留匹配成功的查询。\{action}",
        ),
      )
    }
    { "method": "evo_nearest", "reused": Number(n, ..), .. } if n > 0.0 =>
      notes.push(
        quality_note(
          "sync",
          "evo_reuse",
          "evo 近邻复用\{side}样本 \{n.to_int()} 次。",
          "核对两侧采样周期和容差，统计独立观测时去除重复样本。",
        ),
      )
    {
      "method": "bounded_slerp",
      "interpolated": Number(n, ..),
      "audit": Array(audit),
      "max_gap_ns": String(bound),
      ..
    } => {
      let mut outside = 0
      let mut rejected = 0
      for row in audit {
        match row {
          { "reason": "outside_stream", .. } => outside += 1
          { "reason": "gap_too_large", .. } => rejected += 1
          _ => ()
        }
      }
      if outside > 0 {
        notes.push(
          quality_note(
            "sync",
            "outside_stream",
            "\{outside} 个锚机时刻超出\{side}轨迹范围，无法插值。",
            "检查采集起止时间和时钟偏移。插值需要左右端点，无法外推。",
          ),
        )
      }
      if rejected > 0 {
        notes.push(
          quality_note(
            "sync",
            "gap_too_large",
            "\{side}轨迹在 \{rejected} 个锚机时刻的插值跨度超过 \{advice_duration(bound)}。",
            "对照实际采样周期检查插值上限和断流位置，避免跨越断流插值。",
          ),
        )
      }
      if n > 0.0 {
        notes.push(
          quality_note(
            "sync",
            "interpolated",
            "\{side}轨迹有 \{n.to_int()} 个配对值来自插值。",
            "比较实验时记录插值上限，区分插值和直接观测。",
            level="info",
          ),
        )
      }
    }
    { "method": _, .. } => ()
    {
      "unmatched_axis": Number(n, ..),
      "matched": Number(matched, ..),
      "input": Number(count, ..),
      ..
    } if n > 0.0 => {
      let total = matched.to_int() + n.to_int()
      let shortage = total - count.to_int()
      notes.push(
        quality_note(
          "sync",
          "unmatched_axis",
          "一对一配对时，\{side}轨迹有 \{n.to_int()} 个锚机时刻未匹配。",
          if shortage > 0 {
            "\{total} 个锚机时刻对应 \{count.to_int()} 个\{side}样本，即使放宽容差也至少有 \{shortage} 个时刻无法配对。请核对采样频率和关键帧选择。"
          } else if tolerance == 0L {
            "当前要求时间戳完全一致。核对两侧的时钟基准和时间精度。"
          } else {
            "对照采样周期核对 \{advice_duration(tolerance.to_string())} 的配对容差和已配置的时钟偏移。"
          },
        ),
      )
    }
    _ => ()
  }
}

///|
/// Classify each unavailable raw sample exactly once. A pair with both
/// observations present can only fail the per-member max_span_ns check.
fn evaluation_advice(
  notes : Array[Json],
  id : String,
  frames : Array[Frame],
  valid : Int32,
  span : Int64,
) -> Unit {
  if valid == frames.length() {
    return
  }
  let mut ref_missing = 0
  let mut est_missing = 0
  let mut both = 0
  for f in frames {
    match (f.y.get(id), f.x.get(id)) {
      (None, None) => both += 1
      (None, Some(_)) => ref_missing += 1
      (Some(_), None) => est_missing += 1
      _ => ()
    }
  }
  let missing = ref_missing + est_missing + both
  if missing > 0 {
    let detail = if est_missing == missing {
      "评估窗口内有 \{missing} 个时刻未配到估计样本。"
    } else if ref_missing == missing {
      "评估窗口内有 \{missing} 个时刻未配到参考样本。"
    } else if both == missing {
      "评估窗口内有 \{missing} 个时刻两侧均未配到样本。"
    } else {
      let parts = []
      if ref_missing > 0 {
        parts.push("仅参考侧 \{ref_missing} 个")
      }
      if est_missing > 0 {
        parts.push("仅估计侧 \{est_missing} 个")
      }
      if both > 0 {
        parts.push("两侧均未配到 \{both} 个")
      }
      let breakdown = parts.join("，")
      "评估窗口有 \{missing} 个时刻未配齐样本，其中\{breakdown}。"
    }
    notes.push(
      quality_note(
        "evaluation", "missing_observations", detail, "按缺口时间核对对应侧的采样记录和配对设置，再比较有效帧上的误差。",
      ),
    )
  }
  let rejected = frames.length() - valid - missing
  if rejected > 0 {
    notes.push(
      quality_note(
        "evaluation",
        "span_exceeded",
        "评估窗口有 \{rejected} 帧两侧均已配对，但时差超过 \{advice_duration(span.to_string())}。",
        "核对时钟偏移和最大帧跨度 max_span_ns。仅放宽配对容差无法解除跨度限制。",
      ),
    )
  }
}
