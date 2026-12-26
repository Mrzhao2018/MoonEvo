///|
test "KITTI row major translation, frame clock and malformed rotations" {
  let g = {
    ..input("poses.txt", "test"),
    format: "kitti",
    id: "A",
    offset_ns: "2",
  }
  let s = "0 -1 0 3 1 0 0 4 0 0 1 5"
  let a = load_sources([g], fn(_) { "#poses\n" + s + "\n\n" + s })["A"]
  assert_eq(a[1].t, 100000002L)
  assert_eq(a[1].line, 4)
  assert_true(a[0].p == v(3, 4, 5))
  assert_true(mv(a[0].rot.unwrap(), v(1, 0, 0)) == v(0, 1, 0))
  for row in ["1 0 0 0 0 1 0 0 0 0 -1 0", "1 1 0 0 0 1 0 0 0 0 1 0", "1 2 3"] {
    assert_true(
      (Some(load_sources([g], fn(_) { row })) catch { _ => None }) is None,
    )
  }
}

///|
test "EuRoC wxyz and integer nanoseconds survive bytes and text" {
  let g = {
    ..input("poses.csv", "test"),
    format: "euroc",
    id: "A",
    offset_ns: "-1",
  }
  let text = "#timestamp\n1403715524907143168,1,2,3,0,0,0,1,0,0,0,0,0,0,0,0,0"
  for
    a in [
      load_sources([g], fn(_) { text }),
      load_sources_bytes([g], fn(_) { @utf8.encode(text) }),
    ] {
    let p = a["A"][0]
    assert_eq(p.t, 1403715524907143167L)
    assert_true(mv(p.rot.unwrap(), v(1, 0, 0)) == v(-1, 0, 0))
  }
  assert_true(
    (Some(load_sources([g], fn(_) { text + "\n" + text })) catch { _ => None })
    is None,
  )
}

///|
test "dataset byte readers reject malformed UTF-8 even inside comments" {
  for
    (kind, bytes) in [
      ("kitti", b"#\xff\n1 0 0 0 0 1 0 0 0 0 1 0"),
      ("euroc", b"#\xff\n0,0,0,0,1,0,0,0,0,0,0,0,0,0,0,0,0"),
    ] {
    let g = { ..input("poses", "test"), format: kind, id: "A", }
    let message = try {
      ignore(load_sources_bytes([g], fn(_) { bytes }))
      ""
    } catch {
      e => e.to_string()
    }
    assert_true(message.contains("poses: invalid UTF-8"))
  }
}
