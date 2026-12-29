///|
// Suggest a reader from the first data line in the bounded file preview.
// The full parser still validates all fields and timestamps in the worker.
fn detect_format(preview : String) -> String {
  for line in preview.split("\n") {
    let row = line.trim()
    if row.is_empty() || row.has_prefix("#") {
      continue
    }
    if row.has_prefix("t_ns,robot_id,") {
      return "csv"
    }
    let mut commas = 0
    let mut fields = 0
    let mut space = true
    for c in row {
      if c == ',' {
        commas += 1
      }
      let next = c.is_whitespace()
      if space && !next {
        fields += 1
      }
      space = next
    }
    return match (commas, fields) {
      (16, _) => "euroc"
      (0, 8) => "tum"
      (0, 12) => "kitti"
      _ => ""
    }
  }
  ""
}

///|
// Generate both the preview and the download from one four-corner path.
// KITTI has no explicit timestamp. EuRoC and TUM order quaternion fields
// differently, so an identity rotation must be encoded differently too.
fn sample_rows(format : String, fleet : Bool) -> Array[String] raise {
  let rows = []
  if format == "csv" {
    rows.push("t_ns,robot_id,x,y,z")
  }
  for i, (x, y) in [(0, 0), (1, 0), (1, 1), (0, 1)] {
    let t = i.to_int64() * 1000000000L
    match format {
      "csv" => {
        rows.push("\{t},A,\{x},\{y},0")
        if fleet {
          rows.push("\{t},B,\{x+2},\{y},0")
        }
      }
      "tum" => rows.push("\{i} \{x} \{y} 0 0 0 0 1")
      "kitti" => rows.push("1 0 0 \{x} 0 1 0 \{y} 0 0 1 0")
      "euroc" => rows.push("\{t},\{x},\{y},0,1,0,0,0,0,0,0,0,0,0,0,0,0")
      _ => raise Failure("未知的轨迹格式。")
    }
  }
  rows
}

///|
fn input_hint(reason : StringView) -> String {
  if reason.contains("bad CSV header") {
    "CSV 表头应为 t_ns,robot_id,x,y,z，可追加 ,qx,qy,qz,qw。请核对格式选择。"
  } else if reason.contains("non-increasing time") {
    "同一成员的时间戳必须严格递增，请检查重复或倒序记录。"
  } else if reason.contains("invalid fields") {
    "请核对所选格式、分隔符和每行的列数。"
  } else if reason.contains("invalid quaternion") {
    "请检查四元数的顺序和模长。"
  } else if reason.contains("invalid id") {
    "请检查成员编号是否为空或包含保留字符。"
  } else if reason == "empty" {
    "文件中没有可用的轨迹记录。"
  } else if reason.contains("KITTI requires") {
    "KITTI 按帧号配对，请将两侧格式都设为 KITTI。"
  } else if reason.contains("one robot per file") {
    "算法对比每份文件只支持一个成员。多机轨迹请使用编队分析。"
  } else if reason.contains("different fleet") ||
    reason.contains("missing robot") {
    "两侧成员编号不一致，请检查参考和估计文件的 robot_id。"
  } else if reason.contains("degenerate common fit") ||
    reason.contains("degenerate Sim") {
    "有效拟合点不足或几何退化，请核对时间容差或改用原始轨迹。"
  } else if reason.contains("empty evaluation") ||
    reason.contains("no valid samples") {
    "评估范围内没有可用样本，请检查时钟、时间单位和配对容差。"
  } else if reason.contains("sample budget exceeded") {
    "样本数超出浏览器限制，请缩短片段或使用 CLI。"
  } else {
    reason.to_owned()
  }
}

///|
fn failure_body(message : StringView) -> StringView {
  if message.has_prefix("Failure: ") &&
    message.split_once(" FAILED: ") is Some((_, cause)) {
    cause
  } else {
    message
  }
}

///|
// File names stay in the browser. Map only the worker's known source keys
// back to the appropriate file picker, retaining physical line numbers.
fn input_diagnostic(message : String) -> Json {
  let body = failure_body(message)
  guard body.split_once(":") is Some((source, rest)) else {
    return { "hint": input_hint(body) }
  }
  let index = match source {
    "reference.csv" | "estimate.csv" => ""
    _ => {
      guard source.strip_prefix("estimate-") is Some(id) &&
        !id.is_empty() &&
        id.all(Char::is_ascii_digit) else {
        return { "hint": input_hint(body) }
      }
      id.to_owned()
    }
  }
  let (line, detail) = if rest.split_once(": ") is Some((line, text)) &&
    !line.is_empty() &&
    line.all(Char::is_ascii_digit) {
    (line.to_owned(), text)
  } else {
    ("", rest.trim_start())
  }
  {
    "source": source.to_owned(),
    "index": index,
    "line": line,
    "hint": input_hint(failure_body(detail)),
  }
}

///|
fn model_input(input : Json) -> Json raise {
  match input {
    { "preview": String(text), .. } => @json.to_json(detect_format(text))
    { "format": String(format), "fleet": fleet, .. } =>
      @json.to_json(sample_rows(format, @json.from_json(fleet)))
    { "message": String(message), .. } => input_diagnostic(message)
    _ => raise Failure("缺少轨迹导入参数。")
  }
}
