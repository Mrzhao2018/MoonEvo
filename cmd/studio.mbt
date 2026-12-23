// Standalone viewer for the fully observed synthetic pair only.
// All alignment and metric values come from the native evaluation.

///|
fn studio(report : @e.Report, poses : Map[String, Array[@e.Pose]]) -> String {
  let data : Map[String, Json] = Map([])
  for id in ["A", "B"] {
    data["raw" + id] = @json.to_json(poses[id].map(p => [p.p.x, p.p.y]))
    for mode in ["individual", "shared", "ref"] {
      data[mode + id] = @json.to_json(
        report.plots[mode + ":" + id].map(p => {
          let (x, y) = p.unwrap()
          [x, y]
        }),
      )
    }
  }
  let rows = []
  for i, p in poses["A"] {
    rows.push([p.line, poses["B"][i].line])
  }
  data["rows"] = @json.to_json(rows)
  let scores : Map[String, Double] = Map([])
  for mode in ["raw", "individual", "shared"] {
    scores[mode] = report.metrics[mode + ":team"].rmse.unwrap()
  }
  data["rmse"] = @json.to_json(scores)
  data["time"] = @json.to_json(
    report.plots["spacing_est"].map(p => p.unwrap().0),
  )
  data["measured"] = @json.to_json(
    report.plots["spacing_est"].map(p => p.unwrap().1),
  )
  data["target"] = @json.to_json(
    report.plots["spacing_ref"].map(p => p.unwrap().1),
  )
  let html =
    #|<!doctype html>
    #|<html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
    #|<link rel="icon" href="data:,"><title>MoonEvo Studio · 双机轨迹回放</title>
    #|<style>
    #|*{box-sizing:border-box}body{margin:0;background:#edf2f4;color:#123342;font:15px/1.55 system-ui,sans-serif}main{max-width:1080px;margin:auto;padding:28px 20px}
    #|header,nav,footer,.row{display:flex;align-items:center;gap:10px;flex-wrap:wrap}header{justify-content:space-between;margin-bottom:24px}
    #|b{font-size:21px;letter-spacing:-.5px}b span{font-weight:400;color:#467181}
    #|small,.muted{color:#526c7b}h1{font-size:clamp(20px,3vw,30px);margin:0 0 5px}p{margin:0 0 20px}
    #|section{display:grid;grid-template-columns:1.35fr 1fr;gap:16px}
    #|article,footer{background:white;border:1px solid #d9e4e7;border-radius:14px;padding:20px;min-width:0}
    #|button{border:1px solid #cfdee3;border-radius:8px;font:inherit;padding:7px 13px;background:white;color:inherit;cursor:pointer}
    #|button[aria-pressed=true],#play{background:#123e50;color:#fff}button:hover{border-color:#15877d}
    #|canvas{display:block;width:100%}footer{margin-top:16px}input{flex:1;min-width:80px;accent-color:#098979}
    #|output,strong{font-variant-numeric:tabular-nums}strong{font-size:30px;display:block}hr{border:0;border-top:1px solid #dbe6e9;margin:16px 0}
    #|.legend{display:flex;gap:18px;justify-content:center;font-size:13px}#note{min-height:48px;margin:8px 0 0}#chart{cursor:crosshair}
    #|@media(max-width:740px){section{grid-template-columns:1fr}article,footer{padding:14px}main{padding:14px}button{font-size:13px}}
    #|</style>
    #|<main><header><b>MoonEvo <span>Studio</span></b><small>01 / 双机合成实验　·　离线回放</small></header>
    #|<h1>轨迹对齐后，机间距离还准确吗？</h1><p class="muted">切换配准方式，观察同一时刻的位置偏差与原始机间距离。</p>
    #|<section><article><nav><button data-mode="raw">原始</button><button data-mode="individual">逐机对齐</button><button data-mode="shared">共享对齐</button></nav>
    #|<canvas id="map" width="1100" height="700" aria-label="等比例 XY 轨迹，单位米"></canvas>
    #|<div class="legend"><span style="color:#09847e">● 飞机 A</span><span style="color:#c34d20">● 飞机 B</span><span>┄ 参考轨迹</span></div></article>
    #|<article><small>全时段位置 RMSE</small><strong id="rmse"></strong><p id="note"></p><hr>
    #|<div class="row"><small>当帧原始间距误差</small><b id="gap"></b></div>
    #|<canvas id="chart" width="800" height="310" aria-label="参考与实测间距，点击跳转"></canvas>
    #|<small id="source"></small></article></section>
    #|<footer><button id="play">播放</button><button id="back" aria-label="上一帧">◀</button><button id="next" aria-label="下一帧">▶</button>
    #|<input id="slider" aria-label="时间轴" type="range" min="0" step="1" value="0"><output id="time"></output></footer></main>
    #|<script>
    #|const d=__DATA__, el=id=>document.getElementById(id), slider=el('slider'), last=d.time.length-1
    #|let mode='shared', frame=0, timer=null
    #|slider.max=last
    #|function line(c,pts,color,width=3,dash=[]){
    #| c.beginPath();c.strokeStyle=color;c.lineWidth=width;c.setLineDash(dash)
    #| pts.forEach(([x,y],i)=>i?c.lineTo(x,y):c.moveTo(x,y));c.stroke();c.setLineDash([])
    #|}
    #|function dot(c,[x,y],color,r){
    #| c.beginPath();c.arc(x,y,r,0,Math.PI*2);c.fillStyle=color;c.fill()
    #|}
    #|function draw(i){
    #| frame=Math.max(0,Math.min(last,i));slider.value=frame
    #| const t=d.time[frame], c=el('map').getContext('2d'), xy=([x,y])=>[550+270*x,350-270*y]
    #| c.clearRect(0,0,1100,700);c.font='24px system-ui';c.fillStyle='#597380'
    #| for(let x=-1.5;x<=1.5;x+=.5){
    #|  line(c,[xy([x,-1.05]),xy([x,1.05])],'#e3eaed',2)
    #|  c.fillText(x,535+x*270,676)
    #| }
    #| for(let y=-1;y<=1;y+=.5){
    #|  line(c,[xy([-1.75,y]),xy([1.75,y])],'#e3eaed',2)
    #|  c.fillText(y,18,358-270*y)
    #| }
    #| c.fillText('X (m)',991,676);c.fillText('Y (m)',18,42)
    #| const pos=['A','B'].map(id=>xy(d[mode+id][frame]))
    #| line(c,pos,'#345668',3)
    #| for(const [j,id] of ['A','B'].entries()){
    #|  const ink=j?'#db5d28':'#08847b', ref=d['ref'+id].map(xy), track=d[mode+id].map(xy)
    #|  line(c,track,ink,5);line(c,ref,'#233a4b',3,[10,9])
    #|  dot(c,ref[frame],'#203847',10);dot(c,pos[j],'white',21);dot(c,pos[j],ink,16)
    #| }
    #| const raw=d.measured[frame], plan=d.target[frame]
    #| el('gap').textContent=((raw-plan)*100).toFixed(1)+' cm'
    #| el('time').textContent=t.toFixed(2)+' s　'+(frame+1)+' / '+(last+1)
    #| el('source').textContent='estimate.csv · A 第 '+d.rows[frame][0]+' 行，B 第 '+d.rows[frame][1]+' 行'
    #| el('rmse').textContent=(d.rmse[mode]*100).toFixed(2)+' cm'
    #| el('note').textContent=mode==='individual'?'单独平移抵消了每架飞机的偏移。原始间距仍然偏大。':'两架飞机向相反方向偏移。共同的刚体变换无法消除间距偏差。'
    #| const g=el('chart').getContext('2d'), X=t=>30+726*t/d.time[last], Y=y=>225-460*(y-.9)
    #| g.clearRect(0,0,800,310);g.font='25px system-ui'
    #| line(g,[[X(t),32],[X(t),245]],'#94aab0',2)
    #| for(const [a,color,label] of [[d.measured,'#0b837b','实测'],[d.target,'#c45b30','参考']]){
    #|  line(g,a.map((v,j)=>[X(d.time[j]),Y(v)]),color,4)
    #|  dot(g,[X(t),Y(a[frame])],color,9);g.fillStyle=color;g.fillText(label+' '+a[frame].toFixed(2)+' m',35,Y(a[frame])-18)
    #| }
    #| g.fillStyle='#536d7b';g.fillText('0 s',30,281);g.fillText(d.time[last]+' s',701,281)
    #|}
    #|function stop(){clearInterval(timer);timer=null;el('play').textContent='播放'}
    #|function seek(i){stop();draw(i)}
    #|el('play').onclick=()=>{
    #| if(timer!==null){stop();return}
    #| if(frame===last)draw(0)
    #| el('play').textContent='暂停'
    #| timer=setInterval(()=>{draw(frame+1);if(frame===last)stop()},1000*(d.time[1]-d.time[0]))
    #|}
    #|el('back').onclick=()=>seek(frame-1);el('next').onclick=()=>seek(frame+1)
    #|slider.oninput=()=>seek(Number(slider.value))
    #|el('chart').onclick=e=>seek(Math.round((800*e.offsetX/e.target.clientWidth-30)*last/726))
    #|const buttons=document.querySelectorAll('[data-mode]')
    #|for(const b of buttons)b.onclick=()=>{
    #| mode=b.dataset.mode;for(const other of buttons)other.setAttribute('aria-pressed',b===other)
    #| draw(frame)
    #|}
    #|buttons[2].click()
    #|</script></html>
  html.replace_all(old="__DATA__", new=@json.to_json(data).stringify())
}
