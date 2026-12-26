///|
test "TUM decimal seconds preserve the entire signed nanosecond range" {
  assert_eq(seconds("-9223372036.854775808"), @int64.MIN_VALUE)
  assert_eq(seconds("+9223372036.854775807"), @int64.MAX_VALUE)
  assert_eq(seconds("000000000000000000000000001.02"), 1020000000L)
  assert_eq(seconds("-0.000000001"), -1L)
  assert_eq(seconds("1700000000.123456789"), 1700000000123456789L)
  for
    s in [
      "", "+", "-", ".1", "+-1", "--1", "1.2.3", "1.2e1", "1.0000000000", "9223372036.854775808",
      "-9223372036.854775809", "9223372037", "99999999999999999999999999999",
    ] {
    assert_true((Some(seconds(s[:])) catch { _ => None }) is None)
  }
}

///|
test "reuse field slots without carrying data across IDs or short rows" {
  let header = "t_ns,robot_id,x,y,z\r\n"
  let data = parse(
    header +
    "1,机🚁,1,2,3\r\n2,机🚁,4,5,6\r\n2,B,7,8,9\r\n3,机🚁,0,0,0\r\n",
    "csv",
    offset=2L,
  )
  assert_eq(data["机🚁"].length(), 3)
  assert_eq(data["机🚁"][2].t, 5L)
  assert_eq(data["B"][0].line, 4)
  assert_eq(data["B"][0].p.y, 8.0)
  for
    row in [
      "2,B,0,1", "2,B,0,1,", "2,B,0,,2", "2,B,0,1,2,", "2,,0,0,0", "2,\"B\",0,0,0",
      "2,team,0,0,0", "1,A,0,0,0",
    ] {
    assert_true(
      (Some(parse(header + "1,A,1,2,3\n" + row, "bad")) catch { _ => None })
      is None,
    )
  }
  let tum = "# comment\r\n \t1.02 \t 1\t2  3 0 0 0 1 \r\n"
  assert_eq(parse(tum, "tum", tum_id="A")["A"][0].p.z, 3.0)
  for row in ["2 0 0 0 0 0 0", "2 0 0 0 0 0 0 1 3"] {
    assert_true(
      (Some(parse(tum + row, "bad", tum_id="A")) catch { _ => None }) is None,
    )
  }
}

///|
test "decimal shortcut preserves standard rounding, sign, fallback and invalid inputs" {
  for
    s in [
      "0", "-0", "0.0", "-0.000", "-1", "1.23456789012345", "9007199254740991", "9007199254740993",
      "999999999999999999", "0.0000000000000001", "-3.141592653589793", "1.7976931348623157e308",
      "5e-324", "-2.000000000000000001", "+1.25",
    ] {
    assert_eq(
      number(s[:]).reinterpret_as_uint64(),
      @string.parse_double(s[:]).reinterpret_as_uint64(),
    )
  }
  for
    s in [
      "", "-", "nan", "inf", "-Infinity", "1..2", "--3", "2-0", "0.2.1", "1e500",
    ] {
    assert_true((Some(number(s[:])) catch { _ => None }) is None)
  }
  for i in 0..<10000 {
    let s = "-" +
      (i % 100).to_string() +
      "." +
      (i.to_int64() * 79199882611L).to_string()
    assert_eq(number(s[:]), @string.parse_double(s[:]))
  }
}

///|
test "UTF-8 blocks preserve physical lines, IDs and ordering across boundaries" {
  let header = "\u{FEFF}t_ns,robot_id,x,y,z\r\n"
  let rows = header + "1,机🚁,1,2,3\r\n\n2,B,4,5,6\n3,机🚁,7,8,9"
  let bytes = @utf8.encode(rows)
  for size in 1..<=bytes.length() {
    let data = parse_utf8(bytes, "csv", "", 2L, size)
    assert_eq(data["机🚁"][1].line, 5)
    assert_eq(data["机🚁"][1].t, 5L)
    assert_eq(data["B"][0].p.y, 5.0)
  }
  let bad = @utf8.encode(rows + "\n3,机🚁,7,8,9\n")
  let message = try {
    ignore(parse_utf8(bad, "csv", "", 0L, 1))
    ""
  } catch {
    e => e.to_string()
  }
  assert_true(message.contains("csv:6:"))
  let tum = @utf8.encode("# test\n\n1 0 0 0 0 0 0 1\n2 0 0 0 0 0 0 1\n")
  assert_eq(parse_utf8(tum, "test", "A", 0L, 2)["A"][1].line, 4)
}

///|
test "malformed UTF-8 cannot merge distinct robot IDs into a replacement character" {
  let bytes = b"t_ns,robot_id,x,y,z\n1,\xff,0,0,0\n2,\xfe,1,0,0"
  for size in [1, 262144] {
    let message = try {
      ignore(parse_utf8(bytes, "robots.csv", "", 0L, size))
      ""
    } catch {
      e => e.to_string()
    }
    assert_true(message.contains("robots.csv: invalid UTF-8"))
  }
  // A literal U+FFFD in a valid UTF-8 document still denotes a real ID.
  let valid = @utf8.encode("t_ns,robot_id,x,y,z\n1,\u{FFFD},0,0,0")
  assert_eq(parse_bytes(valid, "csv")["\u{FFFD}"].length(), 1)
}

///|
test "CSV provenance labels are validated before emitting rows" {
  let text = "t_ns,robot_id,x,y,z\n1,A,0,0,0\n2,A,1,0,0"
  for label in ["trial,1.csv", "bad|ref", "bad\nref", "bad\rref", "bad\"ref"] {
    assert_true((Some(parse(text, label)) catch { _ => None }) is None)
    assert_true(
      (Some(parse_bytes(@utf8.encode(text), label)) catch { _ => None }) is None,
    )
  }
  let r = parse(text, "reference")
  let x = parse(text, "estimate")
  x["A"][1] = { ..x["A"][1], source: "trial,1.csv", }
  let mut writes = 0
  let report = Some(
    evaluate_stream(
      { ..example("pair"), alignment: "none", },
      r,
      x,
      trace("", ""),
      emit=fn(_) { writes += 1 },
    ),
  ) catch {
    _ => None
  }
  assert_true(report is None)
  assert_eq(writes, 0)
}
