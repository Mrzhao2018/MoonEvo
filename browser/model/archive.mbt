///|
// Project names previously normalized by JS must still collide after import,
// including names padded by a byte order mark or an ideographic space.
fn archive_trim(s : String) -> String {
  s
  .trim_by(c => c == '\u{FEFF}' || (c.is_whitespace() && c != '\u{85}'))
  .to_owned()
}

///|
fn archive_digits(s : String) -> Bool {
  let digits = s.strip_prefix("-").unwrap_or(s[:])
  !digits.is_empty() && digits.all(Char::is_ascii_digit)
}

///|
// Mark endpoints are compared as exact nanoseconds. A JSON number could
// silently move a timestamp by one or more frames before it reached Studio.
fn archive_mark_ns(value : Json) -> Int64 raise {
  guard value is String(s) &&
    s.length() <= (if s.has_prefix("-") { 20 } else { 19 }) &&
    archive_digits(s) else {
    raise Failure("标注时间应为整数纳秒字符串。")
  }
  @string.parse_int64(s, radix=10) catch {
    _ => raise Failure("标注时间超出 Int64 范围。")
  }
}

///|
fn model_marks(input : Json) -> Json raise {
  guard input is Array(marks) && marks.length() <= 32 else {
    raise Failure("标注应为数组，每次实验最多 32 条。")
  }
  let names : Array[String] = []
  let intervals : Array[(Int64, Int64)] = []
  let result : Array[Json] = []
  for mark in marks {
    let name = match mark {
      { "name": String(s), .. } => archive_trim(s)
      _ => ""
    }
    guard !name.is_empty() && name.length() <= 40 else {
      raise Failure("标注名称应为 1–40 个字符。")
    }
    guard mark is { "kind": String(kind), .. } &&
      kind is ("normal" | "issue" | "recovery" | "other") else {
      raise Failure("标注类型无效。")
    }
    guard mark is { "note": String(note), .. } && note.length() <= 240 else {
      raise Failure("标注备注应为不超过 240 个字符的文本。")
    }
    guard mark is { "segment_ns": [a, b], .. } else {
      raise Failure("标注需要起止时间。")
    }
    let lo = archive_mark_ns(a)
    let hi = archive_mark_ns(b)
    guard lo <= hi else {
      raise Failure("标注结束时间不能早于开始时间。")
    }
    guard !names.contains(name) else { raise Failure("标注名称重复。") }
    guard !intervals.contains((lo, hi)) else {
      raise Failure("标注时间范围重复。")
    }
    names.push(name)
    intervals.push((lo, hi))
    result.push({
      "name": name,
      "kind": kind,
      "note": note,
      "segment_ns": [lo.to_string(), hi.to_string()],
    })
  }
  Json::array(result)
}

///|
const ARCHIVE_INVALID = "项目结构或参数无效"

///|
fn archive_text(
  fields : Map[String, Json],
  key : String,
  limit : Int32,
  required~ : Bool = false,
) -> String raise {
  guard fields.get(key) is Some(String(s)) &&
    s.length() <= limit &&
    (!required || !s.is_empty()) else {
    raise Failure(ARCHIVE_INVALID)
  }
  s
}

///|
fn archive_choice(
  choices : Map[String, Json],
  key : String,
  value : String,
) -> Bool {
  choices.get(key) is Some(Array(options)) &&
  options.contains(Json::string(value))
}

///|
fn archive_time(value : Json) -> Bool {
  value is String(s) && s.length() <= 21 && archive_digits(s)
}

///|
// Version 1 validated this field with JavaScript Number(). Keep its unsigned
// integer prefixes, but do not admit MoonBit separators or hex floats.
fn archive_threshold(text : String) -> Bool {
  let s = archive_trim(text)
  let base = if s.has_prefix("0x") || s.has_prefix("0X") {
    16U
  } else if s.has_prefix("0b") || s.has_prefix("0B") {
    2U
  } else if s.has_prefix("0o") || s.has_prefix("0O") {
    8U
  } else {
    10U
  }
  if base != 10U {
    let digits = s[2:]
    return digits.all(c => c.is_digit(base)) && digits.any(c => c != '0')
  }
  guard s.all(c => c.is_ascii_digit() || c is ('+' | '-' | '.' | 'e' | 'E')) else {
    return false
  }
  let value = @string.parse_double(s) catch { _ => return false }
  value.is_finite() && value >= 1.0e-9
}

///|
// The original project format allowed up to 21 characters for a segment
// boundary. Compare signed decimal strings directly, preserving leading zeros
// for exact lookup in the original timeline.
fn archive_segment(value : Json) -> Bool {
  guard value is [String(a), String(b)] &&
    archive_time(Json::string(a)) &&
    archive_time(Json::string(b)) else {
    return false
  }
  let x = a.trim_start(chars="-0")
  let y = b.trim_start(chars="-0")
  let neg_x = a.has_prefix("-") && !x.is_empty()
  let neg_y = b.has_prefix("-") && !y.is_empty()
  if neg_x != neg_y {
    return neg_x
  }
  let cmp = if x.length() == y.length() {
    x.compare(y)
  } else {
    x.length() - y.length()
  }
  if neg_x {
    cmp >= 0
  } else {
    cmp <= 0
  }
}

///|
fn archive_panel(
  src : Map[String, Json],
  view : Map[String, Json],
  choices : Map[String, Json],
) -> Unit raise {
  if src.get("panel") is Some(panel) {
    guard panel is ("path" | "formation" | "matrix") else {
      raise Failure("实验面板无效。")
    }
    view["panel"] = panel
    if panel is "matrix" {
      guard src.get("pairKey") is Some(String(key)) &&
        key.length() <= 1025 &&
        !key.contains(":") &&
        key.split_once("|") is Some((left, right)) &&
        !left.is_empty() &&
        !right.is_empty() &&
        !right.contains("|") &&
        src.get("pairType") is Some(String(metric)) &&
        archive_choice(choices, "pairType", metric) else {
        raise Failure("矩阵机对或指标无效。")
      }
      view["pairKey"] = Json::string(key)
      view["pairType"] = Json::string(metric)
    }
  }
  if src.get("annotations") is Some(marks) {
    view["annotations"] = model_marks(marks)
  }
  if src.get("segment_ns") is Some(bounds) {
    guard archive_segment(bounds) else {
      raise Failure("片段时间范围无效")
    }
    view["segment_ns"] = bounds
  }
}

///|
// Build an allowlisted request from metadata. The browser supplies live
// selector choices and keeps each file's text outside the JSON bridge.
fn model_archive(input : Json) -> Json raise {
  guard input is Object(run) &&
    run.get("type") is Some(String(kind)) &&
    kind is ("track" | "fleet" | "multi") &&
    run.get("request") is Some(Object(q)) &&
    run.get("names") is Some(Object(files)) &&
    run.get("view") is Some(Object(v)) &&
    run.get("choices") is Some(Object(choices)) else {
    raise Failure(ARCHIVE_INVALID)
  }
  let name = archive_trim(archive_text(run, "name", 64))
  let note = archive_text(run, "note", 240)
  guard !name.is_empty() &&
    v.get("index") is Some(Number(index, ..)) &&
    index >= 0.0 &&
    index <= 9007199254740991.0 &&
    index == index.trunc() else {
    raise Failure(ARCHIVE_INVALID)
  }
  let view : Map[String, Json] = {
    "index": v["index"],
    "metric": Json::string(archive_text(v, "metric", 512)),
  }
  let names : Map[String, Json] = {
    "reference": Json::string(
      archive_text(files, "reference", 512, required=true),
    ),
  }
  let request : Map[String, Json] = {
    "tolerance_ns": Json::string(archive_text(q, "tolerance_ns", 32)),
  }
  let multi = kind == "multi"
  if multi && v.contains("annotations") {
    raise Failure("算法对比不支持实验标注。")
  }
  let fields = if multi {
    [
      ("format", "raceRefType"),
      ("estimate_format", "raceEstType"),
      ("alignment", "raceFit"),
    ]
  } else {
    ["format", "estimate_format", "alignment", "rotation", "sync_mode"].map(k => {
      (k, k)
    })
  }
  for field in fields {
    let (key, selector) = field
    let value = archive_text(q, key, 64)
    guard archive_choice(choices, selector, value) else {
      raise Failure(ARCHIVE_INVALID)
    }
    request[key] = Json::string(value)
  }
  if multi {
    guard q.get("algorithms") is Some(Array(entries)) &&
      entries.length() >= 2 &&
      entries.length() <= 4 &&
      v.get("origin") is Some(origin) &&
      archive_time(origin) &&
      q.get("eval_ns") is Some(Array(bounds)) &&
      (bounds.is_empty() || (bounds.length() == 2 && bounds.all(archive_time))) else {
      raise Failure(ARCHIVE_INVALID)
    }
    let algorithms : Array[Json] = []
    for item in entries {
      guard item is Object(entry) else { raise Failure(ARCHIVE_INVALID) }
      algorithms.push({
        "label": archive_text(entry, "label", 512, required=true),
      })
    }
    view["origin"] = origin
    request["algorithms"] = Json::array(algorithms)
    request["eval_ns"] = Json::array(bounds)
  } else {
    names["estimate"] = Json::string(
      archive_text(files, "estimate", 512, required=true),
    )
    if files.contains("config") {
      names["config"] = Json::string(
        archive_text(files, "config", 512, required=true),
      )
    }
    let threshold = archive_text(q, "threshold_m", 64)
    guard archive_threshold(threshold) else { raise Failure(ARCHIVE_INVALID) }
    request["threshold_m"] = Json::string(threshold)
    for key in ["offset_ns", "interpolate_ns"] {
      request[key] = Json::string(archive_text(q, key, 64))
    }
    view["member"] = Json::string(archive_text(v, "member", 512))
    view["limit"] = Json::string(archive_text(v, "limit", 64))
    archive_panel(v, view, choices)
  }
  {
    "type": kind,
    "name": name,
    "note": note,
    "request": Json::object(request),
    "names": Json::object(names),
    "view": Json::object(view),
  }
}
