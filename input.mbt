///|
pub(all) struct Pose {
  t : Int64
  p : V
  rot : Array[V]?
  line : Int32
  source : String
  normalized : Bool
}

///|
pub fn shift(t : Int64, d : Int64) -> Int64 raise {
  if (d > 0L && t > @int64.MAX_VALUE - d) ||
    (d < 0L && t < @int64.MIN_VALUE - d) {
    fail("timestamp overflow")
  }
  t + d
}

///|
pub fn seconds(s : StringView) -> Int64 raise {
  let parts = s.split(".").to_array()
  if parts.length() > 2 || parts[0].is_empty() {
    fail("bad timestamp")
  }
  let whole = parts[0].trim_start(chars="+-")
  if whole.is_empty() || whole.iter().any(c => c < '0' || c > '9') {
    fail("bad seconds")
  }
  let frac = if parts.length() == 2 { parts[1] } else { "" }
  if frac.length() > 9 || frac.iter().any(c => c < '0' || c > '9') {
    fail("bad ns precision")
  }
  let digits = parts[0].to_owned() +
    frac.to_owned() +
    "000000000"[:9 - frac.length()].to_owned()
  @string.parse_int64(digits, radix=10)
}

///|
fn number(s : StringView) -> Double raise {
  let a = @string.parse_double(s)
  if !a.is_finite() {
    fail("non-finite value")
  }
  a
}

///|
fn quaternion(a : Array[StringView], i : Int32) -> (Array[V], Bool) raise {
  let x = number(a[i])
  let y = number(a[i + 1])
  let z = number(a[i + 2])
  let w = number(a[i + 3])
  let n = x * x + y * y + z * z + w * w
  if n < 1.0e-300 || !n.is_finite() {
    fail("invalid quaternion")
  }
  let k = 2.0 / n
  (
    [
      v(1.0 - k * (y * y + z * z), k * (x * y - z * w), k * (x * z + y * w)),
      v(k * (x * y + z * w), 1.0 - k * (x * x + z * z), k * (y * z - x * w)),
      v(k * (x * z - y * w), k * (y * z + x * w), 1.0 - k * (x * x + y * y)),
    ],
    (n - 1.0).abs() > 1.0e-12,
  )
}

///|
/// Match the browser UTF-8 decoder. Strip one leading BOM, never a data row.
fn document_text(text : String) -> String {
  if text.has_prefix("\u{FEFF}") {
    text[1:].to_owned()
  } else {
    text
  }
}

///|
pub fn parse(
  text : String,
  source : String,
  tum_id~ : String = "",
  offset~ : Int64 = 0L,
) -> Map[String, Array[Pose]] raise {
  let result : Map[String, Array[Pose]] = Map([])
  let tum = tum_id != ""
  let mut cols = if tum { 8 } else { 0 }
  let mut line = 0
  for raw in document_text(text).split("\n") {
    line += 1
    let s = raw.trim()
    if s.is_empty() || (tum && s.has_prefix("#")) {
      continue
    }
    if cols == 0 {
      cols = match s.to_owned() {
        "t_ns,robot_id,x,y,z" => 5
        "t_ns,robot_id,x,y,z,qx,qy,qz,qw" => 9
        _ => fail("\{source}:\{line}: bad CSV header")
      }
      continue
    }
    try {
      let fields = if tum {
        s
        .replace_all(old="\t", new=" ")
        .split(" ")
        .filter(x => !x.is_empty())
        .to_array()
      } else {
        s.split(",").to_array()
      }
      if fields.length() != cols || s.contains("\"") {
        fail("invalid fields")
      }
      let t = shift(
        if tum {
          seconds(fields[0])
        } else {
          @string.parse_int64(fields[0], radix=10)
        },
        offset,
      )
      let id = if tum { tum_id } else { fields[1].to_owned() }
      if ["team", "leaders", "followers"].contains(id) ||
        id == "" ||
        id.iter().any(c => c < ' ') ||
        id.contains_any(chars=",\r\n\"|:") {
        fail("invalid id")
      }
      let i = if tum { 1 } else { 2 }
      let p = v(number(fields[i]), number(fields[i + 1]), number(fields[i + 2]))
      let (rot, normalized) = if cols == 5 {
        (None, false)
      } else {
        let (q, b) = quaternion(fields, i + 3)
        (Some(q), b)
      }
      let stream = result.get_or_init(id, fn() { [] })
      if !stream.is_empty() && stream[stream.length() - 1].t >= t {
        fail("non-increasing time")
      }
      stream.push({ t, p, rot, line, source, normalized, })
    } catch {
      e => fail("\{source}:\{line}: \{e}")
    }
  }
  if result.is_empty() {
    fail("\{source}: empty")
  }
  result
}
