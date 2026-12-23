///|
fn track_fixture() -> Array[Pose] raise {
  parse(
    "0 0 0 0 0 0 0 1\n1 1 0 0 0 0 0 1\n2 0 1 0 0 0 0 1\n3 1 1 0 0 0 0 1\n4 0 2 0 0 0 0 1",
    "gt",
    tum_id="A",
  )["A"]
}

///|
test "a missing hard frame is excluded from every fit and breaks multi-frame RPE" {
  let r = track_fixture()
  let x = r.copy()
  x[2] = { ..x[2], p: v(100, 1, 0), }
  let y = r.filter(p => p.t != 2000000000L)
  let result = compare_tracks(r, [("full", x), ("short", y)], step=2)
  assert_true(
    result
    is {
      "fit_times_ns": ["0", "1000000000", "3000000000", "4000000000"],
      "metrics": {
        "ape_m": {
          "common_indices": [0, 1, 3, 4],
          "runs": [
            {
              "available": { "maximum": Number(n, ..), .. },
              "common": { "rmse": Number(m, ..), .. },
              ..
            },
            { "coverage": 0.8, .. },
          ],
          ..
        },
        "rpe_m": {
          "common_indices": [],
          "runs": [
            { "available": { "valid": 3, .. }, .. },
            { "common": { "rmse": Null, .. }, .. },
          ],
          ..
        },
        ..
      },
      ..
    } &&
    n > 99 &&
    m < 1.0e-10,
  )
}

///|
test "Sim3 estimates independent scales and keeps unscaled RPE" {
  let r = track_fixture()
  let x = r.map(p => { ..p, p: p.p.scale(2.0), })
  let result = compare_tracks(
    r,
    [("full", x), ("identity", r)],
    alignment="sim3",
    fit_ns=["0", "3000000000"],
    eval_ns=["3000000000", "5000000000"],
  )
  assert_true(
    result
    is {
      "times_ns": ["3000000000", "4000000000"],
      "metrics": {
        "rpe_m": {
          "runs": [{ "common": { "rmse": Number(a, ..), .. }, .. }, _],
          ..
        },
        "scaled_rpe_m": {
          "runs": [{ "common": { "rmse": Number(b, ..), .. }, .. }, _],
          ..
        },
        ..
      },
      ..
    } &&
    a > 1 &&
    b < 1.0e-10,
  )
}

///|
test "unavailable orientation, interpolation and invalid comparison requests" {
  let r = track_fixture()
  let y = r.filter(p => p.t != 2000000000L).map(p => { ..p, rot: None, })
  let tracks = [("a", r), ("b", y)]
  let result = compare_tracks(
    r,
    tracks,
    alignment="none",
    interpolate_ns=2000000000L,
  )
  assert_true(
    result
    is {
      "metrics": {
        "raw_m": { "common_indices": [0, 1, 2, 3, 4], .. },
        "raw_deg": { "common_indices": [], .. },
        "rpe_m": { "common_indices": [], .. },
        ..
      },
      ..
    },
  )
  assert_true(
    (Some(compare_tracks(r, tracks, fit_ns=["0", "2000000000"])) catch {
      _ => None
    })
    is None,
  )
  assert_true(
    (Some(compare_tracks(r, tracks, tolerance_ns=1L, interpolate_ns=1L)) catch {
      _ => None
    })
    is None,
  )
  assert_true(
    (Some(compare_tracks(r, [("a", r), ("a", r)])) catch { _ => None }) is None,
  )
}
