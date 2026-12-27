///|
fn table_label(s : String) -> String {
  let out = StringBuilder()
  for c in s {
    if c < ' ' {
      out.write_char(' ')
    } else if "\\|<>&*_~[]`".contains(c.to_string()) {
      out.write_string("&#" + c.to_int().to_string() + ";")
    } else {
      out.write_char(c)
    }
  }
  out.to_string()
}

///|
fn tex_label(s : String) -> String {
  let out = StringBuilder()
  for c in s {
    match c {
      '\\' => out.write_string("\\textbackslash{}")
      '^' => out.write_string("\\textasciicircum{}")
      '~' => out.write_string("\\textasciitilde{}")
      '&' | '%' | '$' | '#' | '_' | '{' | '}' => {
        out.write_char('\\')
        out.write_char(c)
      }
      _ => out.write_char(c)
    }
  }
  out.to_string()
}

///|
fn field(j : Json) -> String {
  match j {
    Null => ""
    String(s) => s
    _ => j.stringify()
  }
}

///|
fn decimal(j : Json) -> String {
  if j is Null {
    return "—"
  }
  let x : Double = @json.from_json(j) catch { _ => return "—" }
  if x != 0 && x.abs() < 0.0005 {
    return x.to_string()
  }
  short(x)
}

///|
fn write_quality(md : StringBuilder, quality : Json) -> Unit raise {
  guard quality is Object(q) && q["robots"] is Object(robots) else {
    fail("invalid input quality")
  }
  md.write_string(
    "\n## 输入数据质量\n\n统计已应用时间偏移的完整输入，未配对、插值或裁剪到评估窗口。双值按参考 / 估计排列。\n\n",
  )
  if q["nominal_time"] is True {
    md.write_string(
      "> KITTI 使用帧号生成的名义 10 Hz 时间轴，无法据此判断真实采样抖动。\n\n",
    )
  }
  md.write_string(
    "|成员|样本数|频率 (Hz)|周期 (ns)|抖动 P95 (ns)|最大间隔 (ns)|长间隔数|重叠时长 (ns)|占参考时长 (%)|\n|---|---:|---:|---:|---:|---:|---:|---:|---:|\n",
  )
  let findings = StringBuilder()
  let ids = robots.keys().to_array()
  ids.sort()
  let value = fn(j : Json) { if j is Null { "—" } else { field(j) } }
  fn rate(j : Json, percent : Bool) -> String raise {
    if j is Null {
      return "—"
    }
    let v : Double = @json.from_json(j)
    let x = if percent { 100.0 * v } else { v }
    if x > 0.0 && x < 0.001 {
      return "<0.001"
    }
    if percent && x < 100.0 && x > 99.999 {
      return ">99.999"
    }
    ((x * 1000.0).round() / 1000.0).to_string()
  }
  for id in ids {
    guard robots[id] is Object(row) &&
      row["reference"] is Object(reference) &&
      row["estimate"] is Object(est) else {
      fail("invalid quality row")
    }
    if row.get("advice") is Some(Array(notes)) {
      for note in notes {
        guard note
          is {
            "level": String(level),
            "scope": String(scope),
            "evidence": String(evidence),
            "suggestion": String(suggestion),
            ..
          } else {
          fail("invalid quality advice")
        }
        let stage = match scope {
          "input" => "完整输入"
          "sync" => "全程配对"
          "evaluation" => "评估窗口"
          _ => fail("invalid quality scope")
        }
        let label = if level == "warning" { "关注" } else { "提示" }
        findings.write_string(
          "- **" +
          table_label(id) +
          " · " +
          stage +
          " · " +
          label +
          "** " +
          table_label(evidence) +
          table_label(suggestion) +
          "\n",
        )
      }
    }
    let pair = fn(key : String) {
      value(reference[key]) + " / " + value(est[key])
    }
    md.write_string(
      "|" +
      [
        table_label(id),
        pair("count"),
        rate(reference["frequency_hz"], false) +
        " / " +
        rate(est["frequency_hz"], false),
        pair("period_ns"),
        pair("jitter_p95_ns"),
        pair("max_gap_ns"),
        pair("long_gaps"),
        value(row["overlap_ns"]),
        rate(row["overlap_fraction"], true),
      ].join("|") +
      "|\n",
    )
  }
  md.write_string(
    "\n周期取相邻间隔的下中位数。抖动 P95 取间隔与周期之差绝对值的第 95 百分位。长间隔超过 3 个周期。重叠时长按两侧首尾时间范围的交集计算，不代表有效配对数。\n",
  )
  let details = findings.to_string()
  if !details.is_empty() {
    md.write_string("\n### 诊断建议\n\n" + details)
  }
}

///|
/// Render the same portable artifacts for CLI and offline Studio.
pub fn publications(r : Report) -> Map[String, String] raise {
  guard r.summary is Object(s) &&
    s["control"] is Object(motion) &&
    s["events"] is Array(events) &&
    s["stability"] is Object(stable) &&
    s["warnings"] is Array(warnings) else {
    fail("invalid evaluation report")
  }
  let md = StringBuilder()
  let tex = StringBuilder()
  let csv = StringBuilder()
  md.write_string("# MoonEvo 轨迹评估报告\n\n")
  md.write_string(
    "版本 " +
    field(s["version"]) +
    " · " +
    field(s["frames"]) +
    " 帧 · 完整帧 " +
    field(s["complete"]) +
    " · 原始跟踪阈值 " +
    field(s["threshold_m"]) +
    " m\n\n",
  )
  md.write_string(
    "时间范围（ns） " +
    field(s["evaluation_start_ns"]) +
    " – " +
    field(s["evaluation_last_ns"]) +
    "\n\n",
  )
  for warning in warnings {
    md.write_string("> " + table_label(field(warning)) + "\n\n")
  }
  md.write_string(
    "机间距离 RMSE 为 " +
    decimal(stable["pair_rmse_m"]) +
    " m，有效样本 " +
    field(stable["valid"]) +
    "/" +
    field(stable["total"]) +
    "。无可用值以 — 标示。\n\n",
  )
  md.write_string(
    "|成员|有效帧|位置 RMSE (m)|速度 RMSE (m/s)|加速度 RMSE (m/s²)|\n|---|---:|---:|---:|---:|\n",
  )
  tex.write_string(
    "\\begin{tabular}{lrrrr}\n\\hline\nID & Valid & RMSE (m) & RMSE (m/s) & RMSE (m/s$^2$) \\\\ \n\\hline\n",
  )
  let ids = motion.keys().to_array()
  ids.sort()
  let response = StringBuilder()
  let sampling = StringBuilder()
  sampling.write_string(
    "\n## 采样与时移窗口\n\n|成员|方式|有效配对|连续段|选用帧索引|网格点|周期 (ns)|最大配对时差 (ns)|\n|---|---|---:|---:|---|---:|---:|---:|\n",
  )
  for id in ids {
    guard motion[id] is Object(m) && m["axes"] is Object(axes) else {
      fail("invalid motion")
    }
    guard m["sampling"] is Object(w) else { fail("invalid sampling window") }
    sampling.write_string(
      "|" +
      [
        table_label(id),
        field(w["method"]),
        field(w["paired"]) + "/" + field(w["frames"]),
        field(w["segments"]),
        if w["grid_count"] == @json.to_json(0) {
          "—"
        } else {
          field(w["first"]) + "–" + field(w["last"])
        },
        field(w["grid_count"]),
        field(w["period_ns"]),
        field(w["max_skew_ns"]),
      ].join("|") +
      "|\n",
    )
    let raw = r.metrics["raw:" + id]
    let numbers = [
      "\{raw.valid}/\{raw.total}",
      decimal(nullable(raw.rmse)),
      decimal(m["velocity_rmse_m_s"]),
      decimal(m["acceleration_rmse_m_s2"]),
    ]
    md.write_string("|" + table_label(id) + "|" + numbers.join("|") + "|\n")
    tex.write_string(
      tex_label(id) +
      " & " +
      numbers.join(" & ").replace_all(old="—", new="--") +
      " \\\\ \n",
    )
    for axis in ["x", "y", "z"] {
      if axes.get(axis) is Some(Object(a)) {
        let label = "- " + table_label(id) + " / " + axis + " "
        if a["lag"] is Object(lag) {
          response.write_string(
            label +
            "运动时移 " +
            decimal(lag["seconds"]) +
            " s，参考帧索引 " +
            field(lag["from"]) +
            "–" +
            field(lag["to"]) +
            "，有效间隔 " +
            field(lag["support"]) +
            (if lag["long_shift"] is True {
              "，时移超过运动段，需复核"
            } else {
              ""
            }) +
            "\n",
          )
        }
        if a["step"] is Object(step) {
          response.write_string(
            label +
            "超调 " +
            decimal(step["overshoot_pct"]) +
            "%，2% 稳定时间 " +
            decimal(step["settling_s"]) +
            " s\n",
          )
        }
      }
    }
  }
  tex.write_string("\\hline\n\\end{tabular}\n")
  if s.get("quality") is Some(quality) {
    write_quality(md, quality)
  }
  md.write_string(sampling.to_string())
  if r.alignment is Object(info) &&
    info["transforms"] is Object(transforms) &&
    transforms.get("sim3") is Some(Object(tf)) {
    md.write_string(
      "\nSim(3) 估计位置尺度 " +
      field(tf["scale"]) +
      "，全队位置 RMSE " +
      decimal(nullable(r.metrics["sim3:team"].rmse)) +
      " m\n",
    )
  }
  for k, m in r.metrics {
    if k.contains("rotation_deg:") && !k.has_prefix("relative_") {
      md.write_string(
        "\n" +
        table_label(k) +
        " · RMSE " +
        decimal(nullable(m.rmse)) +
        " °\n",
      )
    }
  }
  md.write_string(
    "\n## 控制响应\n\n只列出可估计的运动段或阶跃。正时移表示滞后，无法单凭时移区分时钟误差和系统响应。\n\n" +
    response.to_string(),
  )
  csv.write_string(
    "id,kind,first_ns,last_ns,peak_ns,peak_m,return_ns,end,duration_s,pattern,affected,mean_offset_m,centered_rmse_m,lag_x_s,lag_y_s,lag_z_s\n",
  )
  md.write_string(
    "\n## 异常事件（" +
    events.length().to_string() +
    " 段）\n\n按成员列出前 30 段，完整记录见 events.csv。分类依据峰值帧，未确认恢复时持续时间仅计已观测跨度。\n\n|成员|开始 (ns)|峰值 (m)|持续 (s)|模式|结束状态|\n|---|---:|---:|---:|---|---|\n",
  )
  for i, e in events {
    guard e is Object(v) && v["evidence"] is Object(d) else {
      fail("invalid event")
    }
    let id = field(v["id"])
    let row = [
      if id.trim_start().has_prefix("=") ||
        id.trim_start().has_prefix("+") ||
        id.trim_start().has_prefix("-") ||
        id.trim_start().has_prefix("@") {
        "'" + id
      } else {
        id
      },
    ]
    for
      k in [
        "kind", "first_ns", "last_ns", "peak_ns", "peak_m", "return_ns", "end", "duration_s",
      ] {
      row.push(field(v[k]))
    }
    for k in ["pattern", "affected", "mean_offset_m", "centered_rmse_m"] {
      row.push(field(d.get_or_default(k, @json.null)))
    }
    for k in ["x", "y", "z"] {
      row.push(
        if v.get("timing_hint_s") is Some(Object(h)) {
          field(h.get_or_default(k, @json.null))
        } else {
          ""
        },
      )
    }
    csv.write_string(row.join(",") + "\n")
    if i < 30 {
      md.write_string(
        "|" +
        [
          table_label(id),
          row[2],
          decimal(v["peak_m"]),
          decimal(v["duration_s"]),
          row[9],
          row[7],
        ].join("|") +
        "|\n",
      )
    }
  }
  {
    "report.md": md.to_string(),
    "metrics.tex": tex.to_string(),
    "events.csv": csv.to_string(),
  }
}

///|
pub fn comparison_table(summary : Json) -> String raise {
  guard summary is Object(o) &&
    o["labels"] is Array(labels) &&
    o["aggregates"] is Object(groups) else {
    fail("invalid comparison")
  }
  let md = StringBuilder()
  md.write_string(
    "# MoonEvo 实验对比\n\n每条序列取共同有效时间戳。位置使用米，旋转使用度。第一组为基准。\n\n|实验|指标|序列数|样本数|序列等权 RMSE|样本等权 RMSE|\n|---|---|---:|---:|---:|---:|\n",
  )
  for mode in ["raw", "holdout", "relative_position_m", "relative_rotation_deg"] {
    if groups.get(mode) is Some(Array(rows)) {
      for i, row in rows {
        guard row is Object(m) && i < labels.length() else {
          fail("invalid comparison row")
        }
        md.write_string(
          "|" +
          [
            table_label(field(labels[i])),
            mode,
            field(m["series"]),
            field(m["samples"]),
            decimal(m["equal_series"]),
            decimal(m["equal_samples"]),
          ].join("|") +
          "|\n",
        )
      }
    }
  }
  md.to_string()
}
