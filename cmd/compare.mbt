///|
priv struct Run {
  label : String
  contract : String
  series : Map[String, Map[Int64, Double]]
}

///|
fn load_run(folder : String) -> Run raise {
  let path = folder
    .replace_all(old="\\", new="/")
    .trim_end(chars="/")
    .to_owned()
  let label = match path.rev_split_once("/") {
    Some((_, n)) => n.to_owned()
    None => path
  }
  guard @json.parse(read(path + "/summary.json")) is Object(obj) &&
    obj.get("config") is Some(j) &&
    obj.get("schema_version") == Some(Json::number(1)) else {
    fail("unknown report schema")
  }
  let cfg = @e.decode(j.stringify())
  let sources = fn(group : Array[@e.Input]) {
    group.map(x => [x.frame, x.clock, x.source])
  }
  let meta : Json = {
    "reference": @json.to_json(sources(cfg.reference)),
    "estimate": @json.to_json(sources(cfg.estimate)),
    "anchor": cfg.anchor,
    "leaders": @json.to_json(cfg.leaders),
    "template": @json.to_json(cfg.template),
    "tolerance": cfg.tolerance_ns,
    "span": cfg.max_span_ns,
  }
  let series : Map[String, Map[Int64, Double]] = Map([])
  let mut header = true
  for row in read(path + "/samples.csv").split("\n") {
    if row.trim().is_empty() {
      continue
    }
    if header {
      if !row.has_prefix("t_ns,id,metric,value,valid,reason,") {
        fail("bad samples header")
      }
      header = false
      continue
    }
    let f = row.split(",").to_array()
    if f.length() != 9 {
      fail("invalid sample row")
    }
    if f[2] != "raw" && f[2] != "holdout" {
      continue
    }
    let k = f[2].to_owned() + ":" + f[1].to_owned()
    let values = series.get_or_init(k, fn() { Map([]) })
    if f[4] == "0" {
      continue
    }
    let t = @e.ns(f[0].to_owned())
    let v = @string.parse_double(f[3])
    if f[4] != "1" ||
      values.contains(t) ||
      !v.is_finite() ||
      v < 0 ||
      v > 1.0e145 {
      fail("invalid comparison sample")
    }
    values[t] = v
  }
  { label, contract: meta.stringify(), series, }
}

///|
fn compare_runs(folder : String, dirs : Array[String]) -> Unit raise {
  let root = folder.replace_all(old="\\", new="/")
  if root == "" ||
    (
      @fs.path_exists(root) &&
      (!@fs.is_dir(root) || !@fs.read_dir(root).is_empty())
    ) {
    @env.exit(2)
  }
  let runs = []
  for dir in dirs {
    runs.push(load_run(dir))
  }
  let base = runs[0]
  let keys = base.series.keys().to_array()
  keys.sort()
  for run in runs {
    if run.contract != base.contract ||
      keys.length() != run.series.length() ||
      keys.iter().any(k => !run.series.contains(k)) {
      fail("incompatible sources, timing, template or IDs")
    }
  }
  let rows : Array[Json] = []
  for key in keys {
    let times = base.series[key]
      .keys()
      .filter(t => runs.iter().all(r => r.series[key].contains(t)))
      .to_array()
    times.sort()
    let values : Array[Json] = []
    for r in runs {
      let samples = times.map(t => r.series[key][t])
      let stats = @e.stats(samples, times.length())
      values.push({
        "available": r.series[key].length(),
        "rmse_m": match stats.rmse {
          Some(v) => @json.to_json(v)
          None => @json.null
        },
      })
    }
    rows.push({
      "metric": key,
      "common": times.length(),
      "times_ns": @json.to_json(times.map(t => t.to_string())),
      "runs": @json.to_json(values),
    })
  }
  if rows.is_empty() {
    fail("no tracking metrics")
  }
  let summary : Json = {
    "schema_version": 1,
    "labels": @json.to_json(runs.map(r => r.label)),
    "rows": @json.to_json(rows),
  }
  let html =
    #|<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
    #|<title>MoonEvo Studio · 多实验对比</title>
    #|<style>body{background:#eff3f5;color:#183747;font:15px/1.6 system-ui;margin:4vw}main{max-width:1100px;margin:auto}
    #|h1{font-size:24px}p,small{color:#56707a}table{border-collapse:collapse;width:100%;background:white}th,td{padding:13px;text-align:left;border-bottom:1px solid #dee7eb}
    #|th{background:#112e3e;color:white}small{display:block}button{background:white;border:1px solid #cedce1;border-radius:6px;padding:8px 18px;cursor:pointer;margin-bottom:12px}
    #|button[aria-pressed=true]{color:white;background:#126963}div{overflow:auto}i{display:block;background:#16a08e;height:4px;margin:5px 0}</style>
    #|<main><h1>MoonEvo Studio　/　多实验对比</h1><p>每架飞机只在各实验共同有效的时间戳上计算 RMSE（厘米）。条形长度在同一行内可比。请确认任务、坐标系和时间原点一致。</p>
    #|<button id="raw">目标跟踪</button> <button id="holdout">仿射留出</button><div><table><thead></thead><tbody></tbody></table></div></main>
    #|<script>
    #|const data=__COMPARISON__,head=document.querySelector('thead').insertRow(),body=document.querySelector('tbody')
    #|for(const label of ['飞机','共同帧',...data.labels.map((x,i)=>(i+1)+' · '+x)]){
    #| const th=document.createElement('th');th.textContent=label;head.appendChild(th)
    #|}
    #|function show(mode){
    #| body.replaceChildren()
    #| for(const b of document.querySelectorAll('button'))b.setAttribute('aria-pressed',mode===b.id)
    #| for(const r of data.rows.filter(r=>r.metric.startsWith(mode+':'))){
    #|  const tr=body.insertRow();tr.insertCell().textContent=r.metric.split(':')[1];tr.insertCell().textContent=r.common
    #|  const max=Math.max(.000001,...r.runs.map(x=>x.rmse_m))
    #|  for(const x of r.runs){
    #|   const td=tr.insertCell();td.textContent=x.rmse_m==null?'无共同帧':(100*x.rmse_m).toFixed(2)+' cm'
    #|   const bar=document.createElement('i');bar.style.width=100*x.rmse_m/max+'%';td.appendChild(bar)
    #|   const n=document.createElement('small');n.textContent='本次有效 '+x.available;td.appendChild(n)
    #|  }
    #| }
    #|}
    #|document.getElementById('holdout').hidden=!data.rows.some(r=>r.metric.startsWith('holdout:'))
    #|for(const b of document.querySelectorAll('button'))b.onclick=()=>show(b.id)
    #|show('raw')
    #|</script></html>
  create(root)
  save(root + "/comparison.json", summary.stringify())
  save(
    root + "/studio.html",
    html.replace_all(
      old="__COMPARISON__",
      new=summary.stringify().replace_all(old="<", new="\\u003c"),
    ),
  )
  println("Compared \{runs.length()} runs over \{rows.length()} series")
}
