///|
priv struct Run {
  label : String
  contract : String
  series : Map[String, Map[Int64, Double]]
  ticks : Map[String, Array[Int64]]
  rejected : Map[String, Map[String, Int32]]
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
  let ticks : Map[String, Array[Int64]] = Map([])
  let rejected : Map[String, Map[String, Int32]] = Map([])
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
    if f[2] != "raw" &&
      f[2] != "holdout" &&
      f[2] != "relative_position_m" &&
      f[2] != "relative_rotation_deg" {
      continue
    }
    let k = f[2].to_owned() + ":" + f[1].to_owned()
    let values = series.get_or_init(k, fn() { Map([]) })
    let t = @e.ns(f[0].to_owned())
    let axis = ticks.get_or_init(k, fn() { [] })
    if !axis.is_empty() && axis[axis.length() - 1] >= t {
      fail("unordered comparison samples")
    }
    axis.push(t)
    let counts = rejected.get_or_init(k, fn() { Map([]) })
    if f[4] == "0" {
      let reason = f[5].to_owned()
      counts[reason] = counts.get_or_default(reason, 0) + 1
      continue
    }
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
  { label, contract: meta.stringify(), series, ticks, rejected, }
}

///|
/// Maximal runs on the union of observed ticks. Never infer a sampling rate.
fn common_segments(axis : Array[Int64], common : Array[Int64]) -> Array[Json] {
  let parts : Array[Json] = []
  let mut j = 0
  let mut start = 0
  for t in axis {
    if j < common.length() && t == common[j] {
      j += 1
    } else if j > start {
      parts.push({
        "first_ns": common[start].to_string(),
        "last_ns": common[j - 1].to_string(),
        "frames": j - start,
      })
      start = j
    }
  }
  if j > start {
    parts.push({
      "first_ns": common[start].to_string(),
      "last_ns": common[j - 1].to_string(),
      "frames": j - start,
    })
  }
  parts
}

///|
fn nullable_score(value : Double?) -> Json {
  match value {
    Some(x) => @json.to_json(x)
    None => @json.null
  }
}

///|
priv struct Aggregate {
  mut groups : Int32
  mut samples : Int32
  mut mean_squares : Double
  mut squares : Double
}

///|
fn Aggregate::json(a : Aggregate) -> Json {
  {
    "series": a.groups,
    "samples": a.samples,
    "equal_series": if a.groups == 0 {
      @json.null
    } else {
      @json.to_json((a.mean_squares / a.groups.to_double()).sqrt())
    },
    "equal_samples": if a.samples == 0 {
      @json.null
    } else {
      @json.to_json((a.squares / a.samples.to_double()).sqrt())
    },
  }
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
  let required = fn(run : Run) {
    let ids = run.series
      .keys()
      .filter(k => !k.has_prefix("relative_"))
      .to_array()
    ids.sort()
    ids
  }
  let ids = required(base)
  // Reports from before v0.3 may have no directed pose metrics.
  let keys = base.series
    .keys()
    .filter(k => runs.iter().all(r => r.series.contains(k)))
    .to_array()
  keys.sort()
  for run in runs {
    if run.contract != base.contract || required(run) != ids {
      fail("incompatible sources, timing, template or IDs")
    }
  }
  let aggregates : Map[String, Array[Aggregate]] = Map([])
  let rows : Array[Json] = []
  let pair_rows : Array[Json] = []
  for key in keys {
    let is_pair = key.has_prefix("relative_")
    if is_pair && runs.iter().all(r => r.series[key].is_empty()) {
      continue
    }
    let angular = key.has_prefix("relative_rotation_deg:")
    let mode = key.split(":").to_array()[0].to_owned()
    let totals = aggregates.get_or_init(mode, fn() {
      runs.map(_ => Aggregate::{
        groups: 0,
        samples: 0,
        mean_squares: 0.0,
        squares: 0.0,
      })
    })
    let times = base.series[key]
      .keys()
      .filter(t => runs.iter().all(r => r.series[key].contains(t)))
      .to_array()
    times.sort()
    let union : Map[Int64, Bool] = Map([])
    for run in runs {
      for t in run.ticks[key] {
        union[t] = true
      }
    }
    let axis = union.keys().to_array()
    axis.sort()
    let values : Array[Json] = []
    for i, r in runs {
      let samples = times.map(t => r.series[key][t])
      let stats = @e.stats(samples, times.length())
      if stats.rmse is Some(value) {
        let acc = totals[i]
        acc.groups += 1
        acc.samples += samples.length()
        acc.mean_squares += value * value
        acc.squares += value * value * samples.length().to_double()
      }
      let ticks = r.ticks[key]
      let mut longest = 0
      let mut streak = 0
      for t in ticks {
        if r.series[key].contains(t) {
          streak = 0
        } else {
          streak += 1
          if streak > longest {
            longest = streak
          }
        }
      }
      let available = r.series[key].length()
      values.push({
        "total": ticks.length(),
        "invalid": ticks.length() - available,
        "invalid_reasons": @json.to_json(r.rejected[key]),
        "longest_invalid_frames": longest,
        "coverage": available.to_double() / ticks.length().to_double(),
        "common_fraction": if available == 0 {
          @json.null
        } else {
          @json.to_json(times.length().to_double() / available.to_double())
        },
        "available": r.series[key].length(),
        "rmse_m": if angular {
          @json.null
        } else {
          nullable_score(stats.rmse)
        },
        "rmse": nullable_score(stats.rmse),
      })
    }
    let dest = if is_pair { pair_rows } else { rows }
    dest.push({
      "unit": if angular {
        Json::string("deg")
      } else {
        Json::string("m")
      },
      "metric": key,
      "union_frames": axis.length(),
      "common_segments": @json.to_json(common_segments(axis, times)),
      "common": times.length(),
      "times_ns": @json.to_json(times.map(t => t.to_string())),
      "runs": @json.to_json(values),
    })
  }
  if rows.is_empty() {
    fail("no tracking metrics")
  }
  let groups : Map[String, Json] = Map([])
  for mode, totals in aggregates {
    groups[mode] = @json.to_json(totals.map(a => a.json()))
  }
  let summary : Json = {
    "pair_rows": @json.to_json(pair_rows),
    "aggregates": @json.to_json(groups),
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
    #|<div class="row between"><h1>多实验对比</h1><nav style="flex-wrap:wrap"><button id="raw">位置误差</button><button id="holdout">仿射留出</button><button id="relative_position_m">机间位置</button><button id="relative_rotation_deg">机间旋转</button></nav></div>
    #|<p>每条序列只比较共同有效的时间戳。机对按观察方向匹配，缺少姿态时相应选项不可用。请确认任务、坐标系和时间原点一致。</p>
    #|<div class="summary">
    #|<div class="stat">实验数量<b id="runs"></b></div>
    #|<div class="stat">可比序列<b id="count"></b></div>
    #|<div class="stat">最大 RMSE · <span id="unit">cm</span><b id="max"></b></div>
    #|</div>
    #|<style>summary{cursor:pointer;color:#9dd9fa;font:12px system-ui}details{font:12px/1.7 var(--mono);white-space:nowrap}td:nth-child(2){min-width:116px}td small{display:block}td:nth-child(n+3){min-width:245px}</style>
    #|<style>#summaryPanel{padding:14px 20px;margin-bottom:14px}#sumValues{display:flex;flex-wrap:wrap;gap:12px 36px;margin-top:12px}#sumValues strong{display:block;margin:3px 0 6px;font:600 19px var(--mono);color:var(--blue)}#sumValues div{overflow-wrap:anywhere}</style>
    #|<article class="card" id="summaryPanel"><div class="row between"><h2>整体 RMSE</h2><select aria-label="聚合方式" id="weight"><option value="equal_series">每条序列等权</option><option value="equal_samples">每个样本等权</option></select></div>
    #|<div id="sumValues"></div><small id="sumNote"></small></article>
    #|<div class="card scroll"><table><thead></thead><tbody></tbody></table></div>
    #|<p>参与比例为共同帧占本次有效帧的百分比。展开段数可查看首末时间戳。同一指标共用刻度，位置以厘米、旋转以度显示。箭头显示相对首列实验的 RMSE 变化，↓ 表示误差减少。缺少共同帧时不计算差值。</p></main>
    #|<script>
    #|const data=__COMPARISON__,head=document.querySelector('thead').insertRow(),body=document.querySelector('tbody')
    #|document.getElementById('runs').textContent=data.labels.length
    #|for(const label of ['序列','共同帧',...data.labels.map((x,i)=>(i?'实验 '+(i+1):'基准')+' · '+x)]){
    #| const th=document.createElement('th');th.textContent=label;head.appendChild(th)
    #|}
    #|const weight=document.getElementById('weight')
    #|const factor=m=>m==='relative_rotation_deg'?1:100
    #|const suffix=m=>factor(m)===1?'°':' cm'
    #|function totals(mode){
    #| const list=document.getElementById('sumValues'),group=data.aggregates[mode]
    #| list.replaceChildren()
    #| for(const [i,item] of group.entries()){
    #|  const card=document.createElement('div'),score=document.createElement('strong'),name=document.createElement('small')
    #|  name.textContent=(i===0?'基准':'实验 '+(i+1))+' · '+data.labels[i]
    #|  const v=item[weight.value]
    #|  score.textContent=v==null?'无共同帧':(factor(mode)*v).toFixed(3)+suffix(mode)
    #|  card.append(name,score);list.append(card)
    #| }
    #| document.getElementById('sumNote').textContent=group[0].series+' 条可比序列 · 每次实验 '+group[0].samples+' 个共同样本 · '+(weight.value==='equal_series'?'各序列均方误差等权后开方':'所有共同样本的平方误差等权后开方')
    #|}
    #|function show(mode){
    #| totals(mode);weight.onchange=()=>totals(mode)
    #| body.replaceChildren()
    #| for(const b of document.querySelectorAll('button'))b.setAttribute('aria-pressed',mode===b.id)
    #| const scale=factor(mode)
    #| document.getElementById('unit').textContent=suffix(mode)
    #| const rows=data.rows.concat(data.pair_rows).filter(r=>r.metric.startsWith(mode+':'))
    #| const valid=rows.filter(r=>r.common>0)
    #| const max=Math.max(0,...valid.flatMap(r=>r.runs.map(x=>x.rmse)))
    #| document.getElementById('count').textContent=valid.length+' / '+rows.length
    #| document.getElementById('max').textContent=valid.length?(max*scale).toFixed(2):'—'
    #| for(const r of rows){
    #|  const tr=body.insertRow()
    #|  tr.insertCell().textContent='# '+r.metric.split(':')[1].replace('|',' → ');tr.insertCell().textContent=r.common
    #|  const periods=document.createElement('details'),label=document.createElement('summary')
    #|  label.textContent=r.common_segments.length+' 段 / 并集 '+r.union_frames+' 帧'
    #|  periods.append(label)
    #|  for(const seg of r.common_segments){
    #|   const line=document.createElement('div')
    #|   line.textContent=seg.first_ns+' – '+seg.last_ns+' ns · '+seg.frames+' 帧'
    #|   periods.append(line)
    #|  }
    #|  tr.cells[1].append(periods)
    #|  for(const [i,x] of r.runs.entries()){
    #|   const td=tr.insertCell()
    #|   td.textContent=x.rmse==null?'无共同帧':(scale*x.rmse).toFixed(2)+suffix(mode)
    #|   if(i&&x.rmse!=null&&r.runs[0].rmse!=null){
    #|    const delta=(x.rmse-r.runs[0].rmse)*scale
    #|    const badge=document.createElement('span')
    #|    const same=Math.abs(delta)<.005
    #|    badge.textContent=same?'≈ 0.00':(delta<0?'↓ ':'↑ ')+Math.abs(delta).toFixed(2)
    #|    badge.style.color=same?'var(--dim)':delta<0?'var(--teal)':'var(--pink)'
    #|    td.append(badge)
    #|   }
    #|   const track=document.createElement('div');track.className='track'
    #|   const bar=document.createElement('i')
    #|   bar.style.width=(max*scale>=.005&&x.rmse!=null?100*x.rmse/max:0)+'%'
    #|   track.append(bar);td.append(track)
    #|   const pct=v=>v==null?'—':(100*v).toFixed(1)+'%'
    #|   const n=document.createElement('small')
    #|   n.textContent='有效 '+x.available+'/'+x.total+' ('+pct(x.coverage)+') · 参与 '+pct(x.common_fraction)
    #|   td.append(n)
    #|   if(x.invalid){
    #|    const info=document.createElement('details'),title=document.createElement('summary')
    #|    title.textContent='无效 '+x.invalid+' 帧 · 最长连续 '+x.longest_invalid_frames+' 帧'
    #|    info.append(title,document.createTextNode(Object.entries(x.invalid_reasons).map(([k,v])=>k+' × '+v).join(' / ')))
    #|    td.append(info)
    #|   }
    #|  }
    #| }
    #|}
    #|for(const b of document.querySelectorAll('button')){b.disabled=!data.aggregates[b.id];b.onclick=()=>show(b.id)}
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
  println(
    "Compared \{runs.length()} runs over \{rows.length()+pair_rows.length()} series",
  )
}
