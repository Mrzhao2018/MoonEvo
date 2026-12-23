///|
fn read(path : String) -> String raise {
  @fs.read_file_to_string(path) catch {
    _ => fail("cannot read \{path}")
  }
}

///|
fn save(path : String, s : String) -> Unit raise {
  @fs.write_string_to_file(path, s)
}

///|
fn create(path : String) -> Unit raise {
  if !@fs.path_exists(path) {
    if path.rev_split_once("/") is Some((parent, _)) && !parent.is_empty() {
      create(parent.to_owned())
    }
    @fs.create_dir(path)
  }
}

///|
fn load(
  base : String,
  group : Array[@e.Input],
) -> Map[String, Array[@e.Pose]] raise {
  @e.load_sources_bytes(group, fn(path) raise {
    @fs.read_file_to_bytes(base + path) catch {
      _ => fail("cannot read \{base}\{path}")
    }
  })
}

///|
fn demo(name : String, out : String) -> @e.Config raise {
  let cfg = @e.example(name)
  for est in [false, true] {
    save(
      out + (if est { "estimate.csv" } else { "reference.csv" }),
      if name == "timing" {
        @e.timing(est)
      } else if name == "pair" {
        @e.pair(est)
      } else if name == "direction" {
        @e.direction(est)
      } else {
        @e.tetra(est)
      },
    )
  }
  save(out + "config.json", @json.to_json(cfg).stringify(indent=2))
  cfg
}

///|
fn help() -> Unit {
  println(
    (
      #|MoonEvo CLI
      #|  moonevo demo pair|direction|tetra|timing --out DIR [--threshold-m M]
      #|  moonevo eval --config FILE --out DIR [--interpolate-ns MAX] [--threshold-m M] [--rotation] [--evo-sync] [--no-samples]
      #|  moonevo scan --config FILE --out DIR --offsets-ns LIST [--interpolate-ns MAX]
      #|  moonevo flight --data DIR --out DIR [--threshold-m M]
      #|  moonevo compare-tracks --config FILE --out DIR [--interpolate-ns MAX]
      #|  moonevo compare --out DIR RUN1 RUN2 ...
      #|Use a fresh output directory. Compare requires samples.csv (omit --no-samples).
    ),
  )
}

///|
fn execute(args : Array[String]) -> Unit raise {
  match args {
    [_, "--version"] => return println(@e.VERSION)
    [_, "--help"] | [_, "-h"] => return help()
    _ => ()
  }

  if args.length() >= 6 && args[1] == "compare" && args[2] == "--out" {
    compare_runs(args[3], args[4:].to_owned())
    return
  }
  match args {
    [_, "compare-tracks", "--config", file, "--out", dest] =>
      return track_job(file, dest, None)
    [
      _,
      "compare-tracks",
      "--config",
      file,
      "--out",
      dest,
      "--interpolate-ns",
      bound,
    ] => return track_job(file, dest, Some(@e.ns(bound)))
    _ => ()
  }
  let mut rotation = false
  let mut evo_sync = false
  let mut no_samples = false
  let args = if args is [_, "eval", _, _, _, _, ..] {
    let rest = args[:6].to_owned()
    for flag in args[6:] {
      match flag {
        "--rotation" => rotation = true
        "--evo-sync" => evo_sync = true
        "--no-samples" => no_samples = true
        _ => rest.push(flag)
      }
    }
    rest
  } else {
    args
  }
  let n = args.length()
  let (args, threshold) = if n >= 7 &&
    args[1] != "scan" &&
    args[n - 2] == "--threshold-m" {
    (args[:n - 2].to_owned(), @e.event_threshold(args[n - 1]))
  } else {
    (args, 0.1)
  }
  let (args, offsets) = match args {
    [
      exe,
      "scan",
      "--config",
      file,
      "--out",
      dest,
      "--offsets-ns",
      values,
      .. tail,
    ] => {
      let list : Array[Int64] = []
      for x in values.split(",") {
        list.push(@e.ns(x.to_owned()))
      }
      list.sort()
      (
        [exe, "eval", "--config", file, "--out", dest] + tail.to_owned(),
        Some(list),
      )
    }
    _ => (args, None)
  }
  let (args, bound) = match args {
    [_, "eval", "--config", _, "--out", _, "--interpolate-ns", n] =>
      (args[:6].to_owned(), Some(@e.ns(n)))
    _ => (args, None)
  }
  let (op, name, folder) = match args {
    [_, "demo", n, "--out", path] if n == "pair" ||
      n == "tetra" ||
      n == "timing" ||
      n == "direction" => ("demo", n, path)
    [_, "flight", "--data", path, "--out", dest] => ("flight", path, dest)
    [_, "eval", "--config", path, "--out", dest] => ("eval", path, dest)
    _ => {
      help()
      @env.exit(2)
    }
  }
  let root = folder.replace_all(old="\\", new="/")
  let input = name.replace_all(old="\\", new="/")
  if root == "" ||
    (
      @fs.path_exists(root) &&
      (!@fs.is_dir(root) || !@fs.read_dir(root).is_empty())
    ) {
    println("output must be empty")
    @env.exit(2)
  }
  let out = root + "/"
  let base = match op {
    "demo" => out
    "flight" => input + "/"
    _ =>
      match input.rev_split_once("/") {
        Some((d, _)) => d.to_owned() + "/"
        None => ""
      }
  }
  let cfg = match op {
    "demo" => {
      create(root)
      demo(name, out)
    }
    "flight" => @e.decode(read(base + "config.json"))
    _ =>
      @e.decode(read(input)) catch {
        e => {
          println(e.to_string())
          @env.exit(2)
        }
      }
  }
  let a = load(base, cfg.reference)
  let b = load(base, cfg.estimate)
  if offsets is Some(list) {
    if cfg.trace != "" ||
      cfg.reference[0].frame != cfg.estimate[0].frame ||
      a.length() != b.length() {
      fail("scan requires matching frames and streams without flight trace")
    }
    let scans : Map[String, Json] = Map([])
    for id, track in a {
      guard b.get(id) is Some(est) else { fail("missing estimate") }
      scans[id] = @e.scan_offsets(
        track,
        est,
        list,
        @e.ns(cfg.tolerance_ns),
        @e.ns(cfg.max_span_ns),
        eval_ns=cfg.eval_ns,
        interpolate_ns?=bound,
      )
    }
    let report : Json = {
      "config": @json.to_json(cfg),
      "scans": @json.to_json(scans),
    }
    create(root)
    save(out + "scan.json", report.stringify())
    save(out + "scan.html", scan_page(@json.to_json(scans)))
    return
  }
  let tr = @e.trace(
    if cfg.trace == "" {
      ""
    } else {
      read(base + cfg.trace)
    },
    if cfg.checks == "" {
      ""
    } else {
      read(base + cfg.checks)
    },
  )
  if op == "flight" {
    for id, _ in cfg.template {
      for side in [a, b] {
        guard side.get(id) is Some(stream) &&
          stream.length() == tr.lines.length() &&
          !tr.lines.is_empty() &&
          stream.iter().all(p => tr.lines.contains(p.t)) else {
          fail("incomplete flight stream " + id)
        }
      }
    }
  }
  create(root)
  let path = out + "samples.csv"
  let file = if no_samples {
    None
  } else {
    Some(@fs.create(path, allow_existing=false))
  }
  let buf = StringBuilder()
  let mut pending = 0
  let flush = fn() raise {
    if file is Some(handle) && pending > 0 {
      handle.write(@utf8.encode(buf.to_string()))
      buf.reset()
      pending = 0
    }
  }
  let sink = fn(s : String) raise {
    buf.write_string(s)
    pending += s.length()
    if pending >= 524288 {
      flush()
    }
  }
  let result = try {
    let r = @e.evaluate_stream(
      cfg,
      a,
      b,
      tr,
      emit?=if no_samples { None } else { Some(sink) },
      rotation~,
      evo_sync~,
      threshold_m=threshold,
      interpolate_ns?=bound,
    )
    flush()
    r
  } catch {
    e => {
      if file is Some(handle) {
        handle.close()
        @fs.remove_file(path)
      }
      fail("evaluation failed: " + e.to_string())
    }
  }
  if file is Some(handle) {
    handle.close()
  }
  if op == "demo" && (name == "pair" || name == "tetra") {
    @e.assert_demo(name, result)
  }
  if rotation {
    for k, m in result.metrics {
      if k.contains("rotation_deg:") &&
        !k.has_prefix("relative_") &&
        m.rmse is Some(x) {
        println("\{k}  RMSE \{x} deg  (\{m.valid}/\{m.total})")
      }
    }
  }
  save(out + "summary.json", result.summary.stringify())
  save(out + "alignment.json", result.alignment.stringify(indent=2))
  if op == "demo" && (name == "pair" || name == "direction") {
    save(out + "studio.html", studio(result, a, b, name == "direction"))
  }
  if (op == "demo" && name == "tetra") || op == "flight" {
    save(out + "studio.html", fleet_page(cfg, a, b, tr, result))
  }
  for name, text in @e.publications(result) {
    save(out + name, text)
  }
  save(out + "overview.svg", @e.overview(result, cfg))
  for
    k in [
      "individual:team", "shared:team", "sim3:team", "distance_abs:A|B", "holdout:9",
      "raw:7", "raw:team",
    ] {
    if result.metrics.get(k) is Some(s) && s.rmse is Some(x) {
      println("\{k}  RMSE \{x} m  (\{s.valid}/\{s.total})")
    }
  }
}

///|
fn main {
  execute(@env.args()) catch {
    e => {
      println(e.to_string())
      @env.exit(1)
    }
  }
}
