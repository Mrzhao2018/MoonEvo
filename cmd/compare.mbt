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
    #|<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
    #|<link rel="icon" href="data:,"><title>MoonEvo Studio · 多实验对比</title>
    #|<style>
    #|__THEME__
    #|main{max-width:1220px}
    #|h1{font-size:24px;margin:0}p{color:#b5c8de;margin:7px 0 19px}
    #|.row{flex-wrap:wrap}.summary{display:grid;grid-template-columns:repeat(3,1fr);gap:12px;margin-bottom:14px}
    #|.stat{padding:15px 19px;color:#bdd0e6}.stat b{display:block;font:600 25px var(--mono);color:var(--teal);margin-top:6px}
    #|.scroll{overflow:auto}table{border-collapse:collapse;width:100%;text-align:left;font:15px var(--mono)}
    #|td,th{padding:7px 20px;border-bottom:1px solid var(--border)}
    #|th{background:#19273d;color:#ccdef6;font:600 14px system-ui;overflow-wrap:anywhere}
    #|td:first-child,th:first-child{position:sticky;left:0;background:#182539;z-index:1;white-space:nowrap}
    #|td:nth-child(2){color:#bdd0e6}td:nth-child(n+3){min-width:225px}
    #|tr:hover td{background:#203349}tr:last-child td{border:none}
    #|.track{background:#283951;height:6px;border-radius:6px;margin:5px 0}
    #|i{display:block;height:100%;border-radius:6px;background:linear-gradient(90deg,#378ac7,#79ceff)}
    #|td:nth-child(n+4) i{background:linear-gradient(90deg,#178f97,var(--teal))}
    #|small{font:12px system-ui}td span{float:right;font-size:13px}
    #|@media(max-width:640px){.summary{grid-template-columns:1fr 1fr;gap:7px}.stat:last-child{grid-column:span 2}.stat{padding:10px}.stat b{font-size:20px}td,th{padding:10px}.brand{font-size:17px}h1{font-size:21px}}
    #|</style>
    #|<main><header>__BRAND__</div><span class="tag">离线对比</span></header>
    #|<div class="row between"><h1>多实验对比</h1><nav><button id="raw">目标跟踪</button><button id="holdout">仿射留出</button></nav></div>
    #|<p>每架飞机仅比较各实验共同有效的时间戳。请确认任务、坐标系和时间原点一致。</p>
    #|<div class="summary">
    #|<div class="stat">实验数量<b id="runs"></b></div>
    #|<div class="stat">可比较飞机<b id="count"></b></div>
    #|<div class="stat">最大 RMSE · cm<b id="max"></b></div>
    #|</div>
    #|<div class="card scroll"><table><thead></thead><tbody></tbody></table></div>
    #|<p>全表条形共用同一刻度，单位为厘米。箭头显示相对首列实验的 RMSE 变化，↓ 表示误差减少。缺少共同帧时不计算差值。</p></main>
    #|<script>
    #|const data=__COMPARISON__,head=document.querySelector('thead').insertRow(),body=document.querySelector('tbody')
    #|document.getElementById('runs').textContent=data.labels.length
    #|for(const label of ['飞机','共同帧',...data.labels.map((x,i)=>(i?'实验 '+(i+1):'基准')+' · '+x)]){
    #| const th=document.createElement('th');th.textContent=label;head.appendChild(th)
    #|}
    #|function show(mode){
    #| body.replaceChildren()
    #| for(const b of document.querySelectorAll('button'))b.setAttribute('aria-pressed',mode===b.id)
    #| const rows=data.rows.filter(r=>r.metric.startsWith(mode+':'))
    #| const valid=rows.filter(r=>r.common>0)
    #| const max=Math.max(0,...valid.flatMap(r=>r.runs.map(x=>x.rmse_m)))
    #| document.getElementById('count').textContent=valid.length+' / '+rows.length
    #| document.getElementById('max').textContent=valid.length?(max*100).toFixed(2):'—'
    #| for(const r of rows){
    #|  const tr=body.insertRow()
    #|  tr.insertCell().textContent='# '+r.metric.split(':')[1];tr.insertCell().textContent=r.common
    #|  for(const [i,x] of r.runs.entries()){
    #|   const td=tr.insertCell()
    #|   td.textContent=x.rmse_m==null?'无共同帧':(100*x.rmse_m).toFixed(2)+' cm'
    #|   if(i&&x.rmse_m!=null&&r.runs[0].rmse_m!=null){
    #|    const delta=(x.rmse_m-r.runs[0].rmse_m)*100
    #|    const badge=document.createElement('span')
    #|    const same=Math.abs(delta)<.005
    #|    badge.textContent=same?'≈ 0.00':(delta<0?'↓ ':'↑ ')+Math.abs(delta).toFixed(2)
    #|    badge.style.color=same?'var(--dim)':delta<0?'var(--teal)':'var(--pink)'
    #|    td.append(badge)
    #|   }
    #|   const track=document.createElement('div');track.className='track'
    #|   const bar=document.createElement('i')
    #|   bar.style.width=(max>=.00005&&x.rmse_m!=null?100*x.rmse_m/max:0)+'%'
    #|   track.append(bar);td.append(track)
    #|   const n=document.createElement('small');n.textContent='本次有效 '+x.available+' 帧';td.append(n)
    #|  }
    #| }
    #|}
    #|for(const b of document.querySelectorAll('button'))b.onclick=()=>show(b.id)
    #|show('raw')
    #|</script></html>
  create(root)
  save(root + "/comparison.json", summary.stringify())
  save(
    root + "/studio.html",
    html
    .replace_all(old="__BRAND__", new=studio_brand())
    .replace_all(old="__THEME__", new=studio_theme())
    .replace_all(
      old="__COMPARISON__",
      new=summary.stringify().replace_all(old="<", new="\\u003c"),
    ),
  )
  println("Compared \{runs.length()} runs over \{rows.length()} series")
}
