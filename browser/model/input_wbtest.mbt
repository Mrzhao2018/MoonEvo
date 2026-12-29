///|
test "each Studio template round-trips through its suggested trajectory reader" {
  let identity = [@e.v(1, 0, 0), @e.v(0, 1, 0), @e.v(0, 0, 1)]
  for format in ["csv", "tum", "kitti", "euroc"] {
    let rows = sample_rows(format, false)
    let text = rows.join("\n") + "\n"
    assert_eq(detect_format(text), format)
    let g = {
      ..@e.input("reference.csv", "local"),
      format,
      id: if format == "csv" {
        ""
      } else {
        "A"
      },
    }
    let path = @e.load_sources([g], fn(_) { text })["A"]
    assert_eq(path.length(), 4)
    let period = if format == "kitti" { 100000000L } else { 1000000000L }
    for i, (x, y) in [(0.0, 0.0), (1, 0), (1, 1), (0, 1)] {
      assert_eq(path[i].t, i.to_int64() * period)
      assert_true(path[i].p == @e.v(x, y, 0))
      if format == "csv" {
        assert_true(path[i].rot is None)
      } else {
        assert_true(path[i].rot == Some(identity))
      }
    }
  }
}

///|
test "fleet CSV interleaves members on the same clock at a two metre spacing" {
  let csv = sample_rows("csv", true).join("\n")
  let data = @e.parse(csv, "reference.csv")
  assert_eq(data.length(), 2)
  for i, p in data["A"] {
    let peer = data["B"][i]
    assert_eq(peer.t, p.t)
    assert_eq(peer.p.sub(p.p).norm(), 2.0)
    assert_eq(peer.line, p.line + 1)
  }
}

///|
test "preview skips blank lines and comments and does not infer from an ambiguous delimiter" {
  assert_eq(detect_format("\r\n # data\r\n0  1\t2 3  0 0 0 1 \r\n"), "tum")
  assert_eq(detect_format("# a\n# b\n"), "")
  assert_eq(detect_format("0, 1, 2, 3, 4, 5, 6, 7"), "")
  assert_eq(detect_format("0 1 2\nt_ns,robot_id,x,y,z"), "")
}

///|
test "import diagnostic retains algorithm index and physical source line from real parser failures" {
  let text = "t_ns,robot_id,x,y,z\n0,A,0,0,0\n0,A,1,0,0"
  let message = try {
    ignore(@e.parse(text, "estimate-0"))
    ""
  } catch {
    e => e.to_string()
  }
  guard input_diagnostic(message)
    is {
      "source": "estimate-0",
      "line": "3",
      "index": "0",
      "hint": String(hint),
      ..
    } else {
    fail("wrong input location")
  }
  assert_true(hint.contains("严格递增"))
  let empty = input_diagnostic("Failure: file:12 FAILED: reference.csv: empty")
  assert_true(
    empty is { "source": "reference.csv", "line": "", "index": "", .. },
  )
  let other = input_diagnostic("Failure: file:12 FAILED: fit: unknown option")
  assert_true(other is { "hint": "fit: unknown option", .. })
}

///|
test "exported model preserves quotes, non-BMP text and human-readable error messages" {
  let message = "Failure: test FAILED: estimate.csv:2: 🚁 \"A\" <tag>"
  let payload : Json = { "message": message }
  let result = @json.parse(studio("input", payload.stringify()))
  assert_true(
    result is { "value": { "hint": "🚁 \"A\" <tag>", "line": "2", .. }, .. },
  )
  let failure = @json.parse(studio("grid", "[]"))
  assert_true(failure is { "error": "缺少扫描参数。", .. })
}
