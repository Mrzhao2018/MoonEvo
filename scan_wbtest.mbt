///|
test "offset scan reports sign and shared support" {
  let r = parse("t_ns,robot_id,x,y,z\n0,A,0,0,0\n1,A,1,0,0\n2,A,2,0,0", "ref")["A"]
  let x = r.map(p => { ..p, t: p.t + 1L, })
  let report = scan_offsets(r, x, [-1L, 0L], 0L, 0L)
  guard report is Object(o) &&
    o["rows"] is Array(rows) &&
    rows[0] is Object(a) &&
    rows[1] is Object(b) else {
    fail("scan")
  }
  assert_true(o["common"] == @json.to_json(2))
  assert_true(a["common_rmse_m"] == @json.to_json(0.0))
  assert_true(b["common_rmse_m"] == @json.to_json(1.0))
  guard scan_offsets(r, x, [0L, 10L], 0L, 0L) is Object(p) &&
    p["rows"] is Array(z) &&
    z[0] is Object(first) else {
    fail("empty overlap")
  }
  assert_true(first["common_rmse_m"] == @json.null)
}
