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
  // Parse decimal seconds directly. An unsigned magnitude accommodates
  // the extra negative tick at Int64.MIN_VALUE without a float conversion.
  let n = s.length()
  let negative = n > 0 && s[0] == 45
  let mut i = if negative || (n > 0 && s[0] == 43) { 1 } else { 0 }
  let first = i
  let mut whole = 0UL
  while i < n && s[i] != 46 {
    let digit = s[i].to_int() - 48
    if digit < 0 || digit > 9 {
      fail("bad seconds")
    }
    if whole > 922337203UL {
      fail("timestamp overflow")
    }
    whole = whole * 10UL + digit.to_uint64()
    i += 1
  }
  if i == first {
    fail("bad timestamp")
  }
  if whole > 9223372036UL {
    fail("timestamp overflow")
  }
  if i < n {
    i += 1
  }
  let places = n - i
  if places > 9 {
    fail("bad ns precision")
  }
  let mut frac = 0UL
  for j in i..<n {
    let digit = s[j].to_int() - 48
    if digit < 0 || digit > 9 {
      fail("bad ns precision")
    }
    frac = frac * 10UL + digit.to_uint64()
  }
  for _ in places..<9 {
    frac *= 10UL
  }
  let value = whole * 1000000000UL + frac
  let max = if negative { 9223372036854775808UL } else { 9223372036854775807UL }
  if value > max {
    fail("timestamp overflow")
  }
  if value == 9223372036854775808UL {
    @int64.MIN_VALUE
  } else if negative {
    -value.reinterpret_as_int64()
  } else {
    value.reinterpret_as_int64()
  }
}

///|
/// Keep borrowed slices in a reusable row. Only TUM collapses separators.
fn split_row(
  s : StringView,
  tum : Bool,
  fields : Array[StringView],
  count : Int32,
) -> Unit raise {
  let mut first = 0
  let mut k = 0
  for i in 0..<s.length() {
    let c = s[i]
    if c == 34 {
      fail("invalid fields")
    }
    if (if tum { c == 32 || c == 9 } else { c == 44 }) {
      if !tum || first < i {
        if k >= count {
          fail("invalid fields")
        }
        fields[k] = s[first:i]
        k += 1
      }
      first = i + 1
    }
  }
  if k != count - 1 || first == s.length() {
    fail("invalid fields")
  }
  fields[k] = s[first:]
}

///|
fn general_number(s : StringView) -> Double raise {
  let a = @string.parse_double(s)
  if !a.is_finite() {
    fail("non-finite value")
  }
  a
}

///|
// Each divisor is exactly representable. Longer or non-decimal inputs
// retain the standard parser's syntax, rounding and finite-value checks.
let decimal_scale : ReadOnlyArray[Double] = [
  1.0, 10.0, 100.0, 1000.0, 10000.0, 100000.0, 1000000.0, 10000000.0, 100000000.0,
  1000000000.0, 10000000000.0, 100000000000.0, 1000000000000.0, 10000000000000.0,
  100000000000000.0, 1000000000000000.0, 10000000000000000.0, 100000000000000000.0,
]

///|
fn number(s : StringView) -> Double raise {
  let n = s.length()
  let neg = n > 0 && s[0] == 45
  let first = if neg { 1 } else { 0 }
  // At most 18 digits fit in a signed Int64 without checking each step.
  if n == first || n - first > 18 {
    return general_number(s)
  }
  let mut digits = 0L
  let mut frac = 0
  for i in first..<n {
    let c = s[i].to_int()
    if c >= 48 && c <= 57 {
      digits = digits * 10L + (c - 48).to_int64()
    } else if c == 46 && frac == 0 && i > first && i + 1 < n {
      frac = n - i - 1
    } else {
      return general_number(s)
    }
  }
  if digits > 9007199254740991L {
    return general_number(s)
  }
  let value = digits.to_double() / decimal_scale[frac]
  if neg {
    -value
  } else {
    value
  }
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
// Replacement characters could collapse distinct robot IDs into one stream.
fn decode_input(bytes : BytesView, source : String) -> String raise {
  @utf8.decode(bytes) catch {
    _ => fail("\{source}: invalid UTF-8")
  }
}

///|
fn validate_source_label(source : String) -> Unit raise {
  if source.contains_any(chars=",|\n\r\"") {
    fail("unsupported CSV source label")
  }
}

///|
pub fn parse(
  text : String,
  source : String,
  tum_id~ : String = "",
  offset~ : Int64 = 0L,
) -> Map[String, Array[Pose]] raise {
  let mut pending = true
  parse_blocks(
    fn() {
      if !pending {
        return None
      }
      pending = false
      Some(text)
    },
    source,
    tum_id,
    offset,
  )
}

///|
/// Decode complete rows in blocks so a large UTF-8 file never needs a second
/// full-size UTF-16 buffer. Only the first block can have a document BOM.
pub fn parse_bytes(
  bytes : Bytes,
  source : String,
  tum_id~ : String = "",
  offset~ : Int64 = 0L,
) -> Map[String, Array[Pose]] raise {
  parse_utf8(bytes, source, tum_id, offset, 262144)
}

///|
fn parse_utf8(
  bytes : Bytes,
  source : String,
  tum_id : String,
  offset : Int64,
  size : Int32,
) -> Map[String, Array[Pose]] raise {
  let mut start = 0
  parse_blocks(
    fn() raise {
      let n = bytes.length()
      if start >= n {
        return None
      }
      let mut end = start + (n - start).min(size)
      while end < n && bytes[end] != b'\n' {
        end += 1
      }
      // split() supplies the last row, so consume its delimiter only once.
      let text = decode_input(bytes[start:end], source)
      start = if end < n { end + 1 } else { n }
      Some(text)
    },
    source,
    tum_id,
    offset,
  )
}

///|
fn parse_blocks(
  next : () -> String? raise,
  source : String,
  tum_id : String,
  offset : Int64,
) -> Map[String, Array[Pose]] raise {
  validate_source_label(source)
  let result : Map[String, Array[Pose]] = Map([])
  let tum = tum_id != ""
  let mut cols = if tum { 8 } else { 0 }
  let fields : Array[StringView] = Array::make(9, "")
  let mut last_id = ""
  let mut stream : Array[Pose] = []
  let mut line = 0
  while next() is Some(block) {
    let text = if line == 0 { document_text(block) } else { block }
    for raw in text.split("\n") {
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
        split_row(s, tum, fields, cols)
        let t = shift(
          if tum {
            seconds(fields[0])
          } else {
            @string.parse_int64(fields[0], radix=10)
          },
          offset,
        )
        if last_id == "" || (!tum && fields[1] != last_id[:]) {
          let id = if tum { tum_id } else { fields[1].to_owned() }
          if ["team", "leaders", "followers"].contains(id) ||
            id == "" ||
            id.iter().any(c => c < ' ') ||
            id.contains_any(chars=",\r\n\"|:") {
            fail("invalid id")
          }
          stream = result.get_or_init(id, fn() { [] })
          last_id = id
        }
        let i = if tum { 1 } else { 2 }
        let p = v(
          number(fields[i]),
          number(fields[i + 1]),
          number(fields[i + 2]),
        )
        let (rot, normalized) = if cols == 5 {
          (None, false)
        } else {
          let (q, b) = quaternion(fields, i + 3)
          (Some(q), b)
        }
        if !stream.is_empty() && stream[stream.length() - 1].t >= t {
          fail("non-increasing time")
        }
        stream.push({ t, p, rot, line, source, normalized, })
      } catch {
        e => fail("\{source}:\{line}: \{e}")
      }
    }
  }
  if result.is_empty() {
    fail("\{source}: empty")
  }
  result
}
