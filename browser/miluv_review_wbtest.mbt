///|
// Five candidate ticks starting away from the original 28 s sample. Only
// ticks 0 and 4 belong to the position and separation reports.
fn review_fixture() -> FlightReview raise {
  let data =
    #|{"rows":[
    #| [184.9,1,5,-500,499,0.2,1,0,0,0.1],
    #| [184.9,2,5,0,400,0.1,1,6,0.2,0],
    #| [184.9,3,5,-100,0,1,1,2,0,0.2],
    #| [185,1,6,-300,99,1,1,32,null,null],
    #| [185,2,6,-300,99,0,1,36,null,null],
    #| [185,3,6,-300,99,1,1,32,null,null],
    #| [185.1,1,6,-200,99,1,3,24,10,30],
    #| [185.1,2,6,-200,99,1,1,16,10,30],
    #| [185.1,3,6,-200,99,1,1,16,10,30],
    #| [185.2,1,0,null,null,null,1,65,null,null],
    #| [185.2,2,6,-200,99,null,1,1,null,null],
    #| [185.2,3,6,-200,99,null,1,1,null,null],
    #| [185.3,1,5,-100,200,0.19,1,4,0.3,0],
    #| [185.3,2,5,-100,200,1,1,0,0.1,0.1],
    #| [185.3,3,5,-100,200,1,1,0,0.1,0.15]],
    #| "position":[[[0,0.2,0],[0.3,0.1,0.1]],[[0.1,0,0.2],[0,0.1,0.15]]],
    #| "separation":[[[0.5,0.5,0.5],[0.5,0.5,0.5]],[[0.25,0.25,0.25],[0.25,0.25,0.25]]]}
  decode_flight(@json.parse(data[:]))
}

///|
test "flight review keeps all warnings on the full grid but scores only paired ticks" {
  guard flight_review(review_fixture()) is Object(report) else {
    fail("missing flight review")
  }
  assert_eq(report["axis"], @json.to_json([0, -1, -1, -1, 1]))
  // Consecutive mocap, height and anchor exclusions form a single gap.
  // Per-member warning bits (4, 8 and 64) must not leak into the team mask.
  assert_eq(report["gaps"], [{ "start": 1, "end": 3, "flags": 49 }])
  // The weak geometry during the mocap gap is visible but does not enter
  // the warning counts. The large height-contaminated errors never regress.
  let excluded = [1, 2, 3]
  assert_eq(
    report["events"],
    @json.to_json([
      [[], [4], [2], [0], excluded],
      [[0], [0, 1], [], [], excluded],
      [[0], [], [], [0], excluded],
    ]),
  )
  assert_eq(report["triggered"], @json.to_json([1, 1, 1]))
  assert_eq(report["hit"], @json.to_json([0, 0, 1]))
  assert_eq(report["improved"], @json.to_json([1, 1, 0]))
  let joint : Array[Double] = @json.from_json(report["cooperative"])
  let fallback : Array[Double] = @json.from_json(report["fallback"])
  for i, energy in [0.01, 0.01, 0.0625] {
    assert_true((joint[i] - (energy / 2).sqrt()).abs() < 1.0e-12)
  }
  for i, energy in [0.10, 0.05, 0.0225] {
    assert_true((fallback[i] - (energy / 2).sqrt()).abs() < 1.0e-12)
  }
}

///|
test "flight metrics pool squared errors and return extrema on the original timeline" {
  guard flight_review(review_fixture())
    is { "position": Object(pos), "separation": Object(sep), .. } else {
    fail("missing paired metrics")
  }
  assert_eq(pos["wins"], @json.to_json(1))
  assert_eq(pos["best"], @json.to_json([4, 0, 4]))
  assert_eq(pos["worst"], @json.to_json([0, 4, 0]))
  let rmse : Array[Double] = @json.from_json(pos["rmse"])
  assert_true((rmse[0] - (0.15 / 6).sqrt()).abs() < 1.0e-12)
  assert_true((rmse[1] - (0.0825 / 6).sqrt()).abs() < 1.0e-12)
  assert_eq(sep["wins"], @json.to_json(2))
  assert_eq(sep["gain"], @json.to_json(50.0))
  assert_eq(sep["best"], @json.to_json([0, 0, 0]))
  assert_eq(sep["worst"], sep["best"])
}

///|
test "unsupported flight has diagnostics but no estimates, errors or reduction" {
  let sparse = review_fixture().rows[9:12].to_owned()
  guard flight_review({
      rows: sparse,
      position: [[], []],
      separation: [[], []],
    })
    is Object(report) else {
    fail("missing coverage-only report")
  }
  assert_eq(report["axis"], @json.to_json([-1]))
  assert_eq(report["gaps"], [{ "start": 0, "end": 0, "flags": 1 }])
  assert_eq(report["triggered"], @json.to_json([0, 0, 0]))
  for key in ["position", "separation", "cooperative", "fallback"] {
    assert_eq(report[key], @json.null)
  }
}

///|
test "one valid tick separates single-frame gaps, including at the grid boundaries" {
  let input = review_fixture()
  let order = [1, 0, 2, 4, 3]
  let rows = Array::makei(order.length() * 3, i => {
    let row = input.rows[3 * order[i / 3] + i % 3].copy()
    row[0] = Some((1849 + i / 3).to_double() / 10)
    row
  })
  guard flight_review({ ..input, rows, }) is Object(report) else {
    fail("missing separated gaps")
  }
  assert_eq(report["axis"], @json.to_json([-1, 0, -1, 1, -1]))
  assert_eq(report["gaps"], [
    { "start": 0, "end": 0, "flags": 32 },
    { "start": 2, "end": 2, "flags": 16 },
    { "start": 4, "end": 4, "flags": 1 },
  ])
}

///|
test "complete and observation-only grids keep their own gap lists" {
  let input = review_fixture()
  let rows = input.rows[0:3].to_owned()
  for i in 0..<3 {
    let row = input.rows[12 + i].copy()
    row[0] = Some(185.0)
    rows.push(row)
  }
  assert_true(flight_review({ ..input, rows, }) is { "gaps": [], .. })
  let unsupported = flight_review({
    rows: input.rows[3:12].to_owned(),
    position: [[], []],
    separation: [[], []],
  })
  assert_true(
    unsupported is { "gaps": [{ "start": 0, "end": 2, "flags": 49, .. }], .. },
  )
}

///|
test "flight decoder rejects missing fields, truncated rows and nonnumeric observations" {
  for
    s in [
      "{}", "{\"rows\":[[1]],\"position\":[],\"separation\":[]}", "{\"rows\":[[0,1,6,-1,1,1,1,0,true,null]],\"position\":[],\"separation\":[]}",
    ] {
    let data = @json.parse(s[:])
    assert_true((Some(decode_flight(data)) catch { _ => None }) is None)
  }
}

///|
test "flight review rejects inconsistent times, members, flags, observations and metrics" {
  fn rejected(input : FlightReview) -> Bool {
    (Some(flight_review(input)) catch { _ => None }) is None
  }
  for
    (i, column, value) in [
      (12, 0, 185.4),
      (2, 1, 2.0),
      (0, 2, 4.0),
      (0, 4, 500.0),
      (1, 3, -1.0),
      (0, 5, 0.199),
      (0, 6, 3.0),
      (0, 7, 128.0),
      (7, 7, 0.0),
      (0, 8, -1.0),
      (3, 9, 0.0),
      (0, 9, 0.11),
    ] {
    let input = review_fixture()
    input.rows[i][column] = Some(value)
    assert_true(rejected(input))
  }
  let input = review_fixture()
  assert_true(rejected({ ..input, rows: [], }))
  assert_true(rejected({ ..input, position: [[], []], }))
  input.separation[1][0] = [1, 2]
  assert_true(rejected(input))
}
