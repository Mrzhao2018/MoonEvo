///|
fn studio_brand() -> String {
  (
    #|<div class="brand"><svg class="logo" viewBox="0 0 40 40" aria-hidden="true"><defs><linearGradient id="m" x2="1" y2="1"><stop stop-color="#80f8ea"/><stop offset="1" stop-color="#4887ff"/></linearGradient></defs><path d="M32 28A16 16 0 1 1 22 4A14 14 0 0 0 32 28" fill="url(#m)"/><ellipse cx="20" cy="20" rx="21" ry="6" transform="rotate(-32 20 20)" fill="none" stroke="#8cf6ff" stroke-width="1.5"/><circle cx="34" cy="9" r="3" fill="#fff"/></svg><span>MoonEvo <em>Studio</em></span>
  )
}

///|
fn studio_theme() -> String {
  (
    #|:root{color-scheme:dark;--bg:#080e19;--panel:#101a2a;--border:#243348;--dim:#a2b4ca;--teal:#48e5cb;--blue:#6fbaff;--gold:#ffbf70;--pink:#ff8397;--purple:#b09bff;--mono:Consolas,'SFMono-Regular',monospace}
    #|*{box-sizing:border-box}
    #|body{margin:0;background:radial-gradient(ellipse at 28% 0,#122239 0,transparent 53%),var(--bg);color:#eaf3ff;font:14px/1.45 'Segoe UI','Microsoft Yahei UI',sans-serif;font-variant-numeric:tabular-nums;min-height:100vh}
    #|[hidden]{display:none!important}button,select,input{font:inherit;color:inherit;accent-color:var(--teal)}
    #|button,select,input[type=number]{background:#172539;border:1px solid #30425b;cursor:pointer;border-radius:7px;padding:6px 10px;font-size:13px;transition:background .15s,border-color .15s}
    #|button,select{white-space:nowrap}button:hover:not(:disabled),select:hover{background:#20384c;border-color:#508da4}
    #|button:disabled{opacity:.42;cursor:default}button[aria-pressed=true]{background:#133a43;border-color:#25867f;color:var(--teal)}
    #|:focus-visible{outline:2px solid #9eeeff;outline-offset:3px}svg{display:block}main{max-width:1620px;padding:0 clamp(12px,2.3vw,42px) 24px;margin:auto}
    #|header,.row,nav,footer,.brand,.tag,.actions{display:flex;align-items:center;gap:9px}.between,header{justify-content:space-between}
    #|header{height:70px}.brand{font-size:21px;letter-spacing:-.5px;font-weight:650;gap:10px}.brand em{font-style:normal;color:#96abc4;font-weight:400}
    #|.logo{width:37px;height:37px;filter:drop-shadow(0 0 10px #44d8fb33)}
    #|.tag{font-size:12px;color:var(--dim);gap:8px}.tag:before{content:'';display:block;width:7px;height:7px;background:var(--teal);border-radius:50%;box-shadow:0 0 10px #5effe8}
    #|small,.muted{font-size:12px;color:var(--dim)}.num,output{font-family:var(--mono)}h2,h3{margin:0;font-size:15px;letter-spacing:.3px}h3{font-size:13px}
    #|.card,.stat{border:1px solid var(--border);border-radius:13px;background:var(--panel);box-shadow:0 5px 18px #0001}
    #|.card{min-width:0}header .title{font-size:14px;font-weight:500;color:#c8d8eb;border-left:1px solid #35455b;padding-left:18px;margin-left:8px;letter-spacing:0}
  )
}

///|
fn render_page(data : Json) -> String {
  let html =
    #|<!doctype html>
    #|<html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
    #|<link rel="icon" href="data:,"><title>MoonEvo Studio · 飞行复盘</title>
    #|<style>
    #|__THEME__
    #|.lineIcon{display:inline-flex;align-items:center;vertical-align:middle;color:var(--teal);margin-right:8px}
    #|
    #|#stats{display:grid;grid-template-columns:repeat(4,1fr);gap:12px;margin-bottom:14px}
    #|.stat{position:relative;overflow:hidden;padding:13px 16px;background:linear-gradient(110deg,#142235,#101a29)}
    #|.stat:after{content:'';position:absolute;right:-40px;top:-90px;width:200px;height:180px;background:radial-gradient(ellipse,color-mix(in srgb,var(--ink) 11%,transparent),transparent 70%);pointer-events:none}
    #|.stat strong{font:600 29px/1.3 var(--mono);letter-spacing:-1px}.stat .unit{font:14px var(--mono);color:var(--dim);margin-left:5px}
    #|.stat .row{color:#c6d5e7;font-size:13px;font-weight:500}.stat small{display:block}.stat svg{color:var(--ink)}.stat canvas{width:37%;height:47%;position:absolute;right:12px;bottom:24%}
    #|section{display:grid;grid-template-columns:minmax(0,1.82fr) minmax(388px,1fr);gap:14px}
    #|.scene{overflow:hidden;position:relative;isolation:isolate;background:radial-gradient(ellipse at 52% 52%,#142e48,#0a1423 76%);display:flex;flex-direction:column;justify-content:space-between;min-height:450px}
    #|.scene:before{content:'';position:absolute;inset:0;background-image:radial-gradient(#8ea8ce25 .8px,transparent .8px);background-size:23px 23px;mask-image:linear-gradient(black,transparent 65%);z-index:-2}
    #|.scene header{height:auto;padding:14px 16px;background:linear-gradient(#0b1727,transparent);flex-wrap:wrap}
    #|.scene nav{gap:4px}.scene button{font-size:12px;padding:6px 10px}
    #|#map{width:100%;height:100%;position:absolute;inset:0;cursor:grab;touch-action:none;z-index:-1}#map:active{cursor:grabbing}
    #|#chart{display:block;width:100%;height:clamp(115px,16vh,188px);cursor:crosshair}
    #|#sceneFoot{background:linear-gradient(transparent,#0c1829ee 35%);padding:19px 16px 13px;display:flex;flex-direction:column;gap:8px;pointer-events:none}
    #|#sceneFoot button,#sceneFoot label{pointer-events:auto}
    #|#legend,.legend{color:#bccee4;font-size:12px;display:flex;gap:16px;flex-wrap:wrap}
    #|#sceneFoot .row{flex-wrap:wrap}#shape{font:13px var(--mono);color:#c8dbef}
    #|#status{position:absolute;top:62px;left:17px;font:12px var(--mono);color:#97bad0;pointer-events:none;letter-spacing:.5px}
    #|#roster{display:grid;grid-template-columns:repeat(5,1fr);gap:5px;margin:10px 0}
    #|#roster button{display:grid;gap:3px;min-width:0;padding:6px 3px;font:600 14px var(--mono);background:#152135;border-color:#253950}
    #|#roster button[aria-pressed=true]{background:#103c42;border-color:#41d6c3;box-shadow:inset 0 0 12px #49eacd0c}
    #|#roster small{font:12px var(--mono);color:#afc3da}#roster button[aria-pressed=true] small{color:white}
    #|#coord{font:13px var(--mono);color:#bbcee5}#coord b{color:white}
    #|.side{display:flex;flex-direction:column;gap:12px}
    #|.side .card{padding:15px 17px}
    #|#detail{flex:1;display:flex;flex-direction:column;justify-content:space-between;gap:9px}
    #|#modes{margin:12px 0;flex-wrap:wrap}#detail .row{flex-wrap:wrap}#measure{max-width:146px}
    #|#gap{font:600 24px/1.2 var(--mono);color:var(--teal)}#peakLabel{font:13px var(--mono);color:var(--gold)}
    #|#source{font:12px var(--mono);color:#b2c6df}#note{color:#b0c4db;font-size:13px}
    #|#timeline{margin-top:14px;padding:13px 18px 16px}
    #|#play{background:var(--teal);border-color:transparent;color:#042623;min-width:72px;font-weight:bold}
    #|#time{white-space:nowrap;font-size:16px;color:#f3f8ff}
    #|#slider{width:100%;margin:0;display:block;cursor:pointer;position:absolute;inset:0;height:100%;opacity:0}
    #|#scrub{cursor:pointer;touch-action:none;position:relative;height:62px;margin-top:6px}#scrub:focus-within{outline:1px solid #53798b}
    #|#ruler{width:100%;height:100%}
    #|#spacing{margin-top:12px;flex-wrap:wrap;padding:11px 17px}#threshold{width:92px}
    #|#legend i,.legend i{font-style:normal}#nearest{font:600 15px var(--mono);margin-left:6px}
    #|#hint{position:absolute;display:none;z-index:3;padding:5px 8px;border-radius:6px;background:#071422ef;border:1px solid #39526d;font:13px var(--mono);pointer-events:none;white-space:nowrap}
    #|#readout{position:relative}#peak,#worst{font-size:12px;padding:5px 9px}
    #|#stats .stat{min-width:0}.wrap{flex-wrap:wrap}
    #|@media(min-width:1450px) and (min-height:900px){.scene{min-height:545px}.side .card{padding:19px 22px}#roster button{padding:9px 4px}}
    #|@media(max-height:830px) and (min-width:961px){
    #| header{height:54px}.stat{padding:8px 13px}.stat strong{font-size:25px}#stats{margin-bottom:9px}
    #| .side{gap:8px}.side .card{padding:11px 14px}#roster{margin:6px 0}#roster button{padding:4px 2px}
    #| #detail{gap:6px}#timeline{margin-top:9px;padding:9px 14px}#scrub{height:49px}#chart{height:110px}.scene{min-height:408px}
    #|}
    #|@media(max-width:960px){section{grid-template-columns:1fr}.scene{min-height:480px}.side{display:grid;grid-template-columns:1fr 1fr}.stat canvas{display:none}header .title{display:none}.stat strong{font-size:24px}}
    #|@media(max-width:720px){#stats{grid-template-columns:1fr 1fr;gap:7px}.brand{font-size:18px}.logo{width:29px}.stat{padding:10px}.stat strong{font-size:23px}.stat .row{font-size:12px}
    #| .side{display:flex}.scene{min-height:412px}.scene header{padding:10px}#sceneFoot{padding:10px}#legend{gap:7px}.scene small{display:none}#shape{font-size:12px}
    #| #timeline{padding:11px}#timeline .legend{gap:9px}.actions{gap:4px}.actions button,.actions select{padding:6px 8px}#time{font-size:14px}
    #| #spacing{align-items:start}#status{top:55px;font-size:11px}#stats small{font-size:11px}.scene h2{font-size:13px}header{height:56px}}
    #|#views{margin:0 0 12px;flex-wrap:wrap}#views small{margin-left:auto}
    #|#relations{grid-template-columns:minmax(0,1.24fr) minmax(340px,1fr)}
    #|#relations article{padding:16px;min-width:0}
    #|#cells{overflow:auto;text-align:center;margin:8px 0}
    #|#cells table{width:100%;border-spacing:3px;font:13px var(--mono)}
    #|#cells th{height:23px;min-width:20px;color:var(--dim)}
    #|#cells td{padding:0}
    #|#cells button{padding:0 2px;height:clamp(28px,3.4vh,40px);border-color:transparent;width:100%;min-width:43px;font:13px var(--mono);color:white}
    #|#cells button:hover,#cells button[aria-pressed=true]{border-color:white;box-shadow:0 0 0 1px white}
    #|#cells.pair button{height:74px;font-size:19px}
    #|#vectors{width:100%;height:245px;touch-action:none;cursor:grab;display:block;background:radial-gradient(ellipse,#193654,transparent 73%)}
    #|#relativePlot{width:100%;height:120px;display:block;cursor:crosshair}
    #|#readings{font:15px/1.8 var(--mono);margin:9px 0}
    #|#pairValue{font:600 21px var(--mono);color:var(--teal)}
    #|#pairRows{overflow-wrap:anywhere}
    #|@media(max-width:1050px){#relations{grid-template-columns:1fr}#relations article{padding:12px}#views small{display:none}#cells th:first-child{position:sticky;left:0;background:var(--panel)}}
    #|</style>
    #|<main><header>__BRAND__<span id="title" class="title"></span></div><span class="tag" id="tag"></span></header>
    #|<div id="stats"></div>
    #|<div class="row" id="views"><button id="pathView">轨迹复盘</button><button id="pairView">机间关系</button><small>两个视图共用时间轴</small></div>
    #|<section id="relations" hidden>
    #|<article class="card">
    #|<div class="row between wrap"><h2>机间误差矩阵</h2><select id="pairMetric" aria-label="机对指标"><option value="distance">间距绝对误差 · cm</option><option value="position">相对位置误差 · cm</option><option value="angle">相对旋转误差 · °</option></select></div>
    #|<p class="muted" id="basis"></p><div id="cells"></div>
    #|<div class="row between"><small>行 → 列　·　点选机对</small><small id="heatScale"></small></div>
    #|<p id="explain" class="muted" hidden>B 绕 A 转过 90°，自身也转过 90°。从 A 看，B 从正前方移到左侧。从 B 看，A 始终在正后方。试试交换行和列。</p>
    #|<div id="readings"></div><small id="pairRows"></small>
    #|</article>
    #|<article class="card">
    #|<div class="row between wrap"><h2 id="pairTitle"></h2><output id="pairValue"></output></div>
    #|<canvas id="vectors" aria-label="拖动旋转相对向量"></canvas>
    #|<div class="row between wrap"><div class="legend"><i style="color:var(--gold)">━ 参考</i><i style="color:var(--teal)">━ 测量</i><i style="color:var(--pink)">┅ 偏差</i></div><button id="vectorReset">复位视角</button></div>
    #|<canvas id="relativePlot" aria-label="机对误差曲线，点击定位"></canvas>
    #|<div class="row between wrap"><small id="pairPeak"></small><button id="pairJump">定位峰值</button></div>
    #|</article></section>
    #|<section id="trajectory">
    #|<article class="card scene">
    #|<canvas width="1400" height="840" id="map" aria-label="三维位置，拖动旋转，滚轮缩放"></canvas>
    #|<header><h2><span class="lineIcon" data-icon="cube"></span>空间轨迹</h2>
    #|<nav><button id="orbit">3D</button><button id="top">俯视 XY</button><button id="reset" title="恢复默认视角">复位</button><button id="expand" aria-label="放大场景" title="放大场景">⛶</button></nav></header>
    #|<div id="status"></div>
    #|<div id="sceneFoot">
    #|<div class="row between" id="shapePanel" hidden><span id="shape"></span><div class="row"><label><input type="checkbox" id="edges" checked> 连线</label><button id="collapse">最低体积比</button></div></div>
    #|<div class="row between"><div id="legend"></div><small>拖动旋转 · 滚轮缩放</small></div>
    #|</div></article>
    #|<div class="side">
    #|<article class="card">
    #|<div class="row between"><h2 id="selection">单机跟踪</h2><small id="rosterUnit">当前误差 · cm</small></div>
    #|<div id="roster" hidden></div>
    #|<nav id="modes"><button data-mode="raw">原始</button><button data-mode="individual">逐机对齐</button><button data-mode="shared">共享对齐</button></nav>
    #|<div id="coord"></div><div id="note"></div>
    #|</article>
    #|<article class="card" id="detail">
    #|<div class="row between"><h2 id="metric"></h2><b id="gap"></b></div>
    #|<div class="row between" id="series"><select id="measure" aria-label="误差指标"><option value="raw">目标跟踪</option><option id="residual" value="holdout">仿射留出</option></select>
    #|<div class="actions"><button id="peak">定位峰值</button><button id="worst">全队最大</button></div></div>
    #|<div id="readout"><canvas id="chart" width="800" height="290" aria-label="误差曲线，点选跳转"></canvas><div id="hint"></div></div>
    #|<div id="peakLabel"></div><div id="source"></div>
    #|</article></div>
    #|</section>
    #|<div class="card" id="timeline">
    #|<div class="row between wrap">
    #|<div class="row wrap"><div class="actions"><button id="play">▶ 播放</button><button id="back" aria-label="上一帧">◀</button><button id="next" aria-label="下一帧">▶</button><select id="rate" aria-label="播放速度"><option value=".5">0.5×</option><option value="1" selected>1×</option><option value="2">2×</option></select></div>
    #|<output id="time"></output><small id="count"></small></div>
    #|<div class="legend" id="events"></div></div>
    #|<div id="scrub"><canvas id="ruler"></canvas><input id="slider" aria-label="时间轴" type="range" min="0" value="0" step="1"></div>
    #|</div>
    #|<div id="spacing" class="card row between" hidden><div><h3>最近机对 <span id="nearest"></span></h3><small id="coverage"></small></div>
    #|<div class="row wrap"><label>间距提醒 (m)　<input id="threshold" type="number" min="0" step="any" placeholder="未设置"></label><small id="below"></small></div>
    #|<div class="actions"><button id="minimum">最小间距</button><button id="breach">下一次低于阈值</button></div></div>
    #|</main>
    #|<script>
    #|
    #|const d=__DATA__, el=id=>document.getElementById(id), slider=el('slider'), last=d.time.length-1
    #|const ctx=el('map').getContext('2d')
    #|const fleet=d.ids.length>2
    #|let frame=0,mode=fleet||d.direction?'raw':'shared',yaw=fleet?1.72:-.55,pitch=fleet ? .53:.78,zoom=1,drag=null,playing=false,prev=0,clock=0
    #|slider.max=last
    #|slider.style.pointerEvents='none'
    #|const colors=['#48e5cb','#ffbf70'], ids=d.ids
    #|let center=d.direction?[.5,.5,0]:[0,0,0],scale=278
    #|let selected=fleet?ids.find(id=>!d.leaders.includes(id)):ids[0],hits=[]
    #|const leader=id=>fleet&&d.leaders.includes(id)
    #|function choose(id){selected=id;draw(frame)}
    #|
    #|const home=[yaw,pitch],blue='#6fbaff',pink='#ff8397',purple='#b09bff',[mint,gold]=colors
    #|const icons={cube:'M12 2 22 7.5V17L12 22 2 17V7.5L12 2M2 7.5 12 13 22 7.5M12 13V22',wave:'M1 12H6L10 3 14 21 18 12H23',span:'M2 5V19M22 5V19M5 12H19M8 9L5 12 8 15M16 9L19 12 16 15',aim:'M12 1V6M12 18V23M1 12H6M18 12H23M21 12A9 9 0 1 1 3 12A9 9 0 1 1 21 12M14 12A2 2 0 1 1 10 12A2 2 0 1 1 14 12'}
    #|const icon=k=>'<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"><path d="'+icons[k]+'"/></svg>'
    #|el('title').textContent=d.direction?'等距转向实验':fleet?'十机仿射编队复盘':'双机间距复盘'
    #|el('tag').textContent=(d.flight?'本地实飞':'合成示例')+'  /  '+ids.length+' 机'
    #|el('modes').hidden=fleet
    #|el('series').hidden=!fleet
    #|el('roster').hidden=!fleet
    #|el('legend').innerHTML=(fleet?'<i style="color:var(--gold)">◆ 领机</i><i style="color:var(--teal)">● 跟随机</i>':'<i style="color:var(--teal)">● A</i><i style="color:var(--gold)">● B</i>')+'<span>┅ 目标</span><span>━ 测量</span>'
    #|if(fleet){
    #| for(const id of ids){
    #|  const button=document.createElement('button')
    #|  button.innerHTML='<span style="color:'+(leader(id)?gold:mint)+'">'+(leader(id)?'◆ ':'● ')+id+'</span><small></small>'
    #|  button.id='robot'+id;button.onclick=()=>choose(id)
    #|  el('roster').appendChild(button)
    #| }
    #|}else{
    #| el('selection').textContent='位置对齐'
    #| el('rosterUnit').textContent='间距取自原始数据'
    #| el('metric').textContent='双机间距偏差'
    #|}
    #|function project(p){
    #| const x=p[0]-center[0],y=p[1]-center[1],z=p[2]-center[2]
    #| const u=x*Math.cos(yaw)-y*Math.sin(yaw),v=x*Math.sin(yaw)+y*Math.cos(yaw)
    #| const h=v*Math.sin(pitch)+z*Math.cos(pitch)
    #| return [700+scale*zoom*u,420-scale*zoom*h,z*Math.sin(pitch)-v*Math.cos(pitch)]
    #|}
    #|function path(c,points,color,width=3,dash=[]){
    #| c.beginPath();c.strokeStyle=color;c.lineWidth=width;c.setLineDash(dash)
    #| let pen=false
    #| for(const p of points){
    #|  if(!p){pen=false;continue}
    #|  if(pen)c.lineTo(p[0],p[1]);else c.moveTo(p[0],p[1])
    #|  pen=true
    #| }
    #| c.stroke();c.setLineDash([])
    #|}
    #|function dot(c,p,color,r){c.beginPath();c.arc(p[0],p[1],r,0,Math.PI*2);c.fillStyle=color;c.fill()}
    #|// Keep the measured coordinates fixed. Move only the numbered labels.
    #|function placeLabels(markers){
    #| const placed=[]
    #| for(const marker of markers){
    #|  const [x,y]=marker.p
    #|  let tag=[x,y]
    #|  const clear=p=>placed.every(m=>Math.hypot(p[0]-m.tag[0],p[1]-m.tag[1])>=62)
    #|  if(!clear(tag)){
    #|   search:for(let radius=70;radius<=350;radius+=35){
    #|    for(let n=0;n<12;n++){
    #|     const angle=n*Math.PI/6
    #|     const p=[x+radius*Math.cos(angle),y+radius*Math.sin(angle)]
    #|     if(p[0]<32||p[0]>1368||p[1]<32||p[1]>808)continue
    #|     if(clear(p)&&markers.every(m=>Math.hypot(p[0]-m.p[0],p[1]-m.p[1])>=48)){
    #|      tag=p;break search
    #|     }
    #|    }
    #|   }
    #|  }
    #|  placed.push({...marker,tag})
    #| }
    #| return placed
    #|}
    #|function scene(){
    #| if(fleet){
    #|  const points=ids.map(id=>d['ref'+id][frame])
    #|  center=[0,1,2].map(k=>points.reduce((s,p)=>s+p[k],0)/points.length)
    #|  const radius=Math.max(.5,...points.map(p=>Math.hypot(...p.map((v,j)=>v-center[j]))))
    #|  scale=302/radius
    #| }
    #|
    #| const s=Math.min(map.clientWidth/(fleet?920:1330),map.clientHeight/(map.clientWidth<550?990:840))
    #| map.width=map.clientWidth*2;map.height=map.clientHeight*2
    #| ctx.setTransform(2*s,0,0,2*s,map.width/2-1400*s,map.height/2-840*s)
    #| const floor=fleet?Math.min(...ids.map(id=>d['ref'+id][frame][2]))-.18:-.32
    #| const step=.25
    #| for(let k=-16;k<=16;k++){
    #|  for(const swap of [false,true]){
    #|   path(ctx,[-4,4].map(v=>project([center[0]+(swap?v:k*step),center[1]+(swap?k*step:v),floor])),k%4?'#577caf32':'#6199d250',1.5)
    #|  }
    #| }
    #| ctx.font='22px Consolas'
    #| const base=[Math.max(105,700-map.clientWidth/(2*s)+105),600],o=project(center)
    #| for(const [i,axis] of ['X','Y','Z'].entries()){
    #|  if(i===2&&pitch===Math.PI/2)continue
    #|  const q=project(center.map((v,j)=>v+(i===j?81/(scale*zoom):0)))
    #|  const tip=[base[0]+q[0]-o[0],base[1]+q[1]-o[1]],color=[pink,mint,blue][i]
    #|  path(ctx,[base,tip],color,3);dot(ctx,tip,color,5);ctx.fillStyle=color;ctx.fillText(axis,tip[0]+7,tip[1]-6)
    #| }
    #| el('status').textContent='网格 0.25 m  /  '+zoom.toFixed(1)+'×'
    #| if(fleet&&el('edges').checked){
    #|  for(const kind of ['ref','raw']){
    #|   const points=d.leaders.map(id=>d[kind+id][frame])
    #|   if(points.some(p=>!p))continue
    #|   const v=points.map(project)
    #|   if(kind==='raw'){
    #|    const tint=ctx.createLinearGradient(470,100,900,670)
    #|    tint.addColorStop(0,'#51afff35');tint.addColorStop(1,'#5475ff09')
    #|    for(let i=0;i<4;i++){
    #|     ctx.beginPath()
    #|     v.forEach(([x,y],j)=>{if(j!==i)ctx.lineTo(x,y)})
    #|     ctx.fillStyle=tint;ctx.fill()
    #|    }
    #|   }
    #|   for(let j=0;j<4;j++)for(let k=j+1;k<4;k++){
    #|    path(ctx,[v[j],v[k]],kind==='ref'?'#bad8ff99':'#79c7ff',2.8,kind==='ref'?[8,9]:[])
    #|   }
    #|  }
    #| }
    #| if(fleet&&el('threshold').valueAsNumber>d.nearest[frame].distance){
    #|  const n=d.nearest[frame]
    #|  path(ctx,[n.a,n.b].map(id=>project(d['raw'+id][frame])),'#ff536e',8)
    #| }
    #| const markers=[]
    #| ids.forEach((id,j)=>{
    #|  const ink=fleet?(leader(id)?colors[1]:colors[0]):colors[j%colors.length],track=d[mode+id],ref=d['ref'+id]
    #|  if(!fleet)path(ctx,ref.map(project),'#a4bbc5',3,[9,10])
    #|  if(!fleet)path(ctx,track.map(p=>p&&project(p)),ink+'77',3)
    #|
    #|  const tail=track.slice(Math.max(0,frame-42),frame+1).map(p=>p&&project(p))
    #|  ctx.shadowBlur=14;ctx.shadowColor=ink;path(ctx,tail,ink,5);ctx.shadowBlur=0
    #|  if(!track[frame])return
    #|  const p=project(track[frame]),q=project(ref[frame]),foot=project([...track[frame].slice(0,2),floor])
    #|  path(ctx,[p,foot],ink+'73',2,[5,6]);dot(ctx,foot,ink+'44',10)
    #|  path(ctx,[p,q],pink,4,[7,4]);dot(ctx,q,'#eefaff',7)
    #|  markers.push({p,id,ink})
    #| })
    #| if(!fleet&&markers.length===2)path(ctx,markers.map(m=>m.p),'#9fb5bc')
    #| hits=placeLabels(markers.sort((a,b)=>a.p[2]-b.p[2]))
    #| for(const {p,tag,ink} of hits){
    #|  if(tag[0]!==p[0]||tag[1]!==p[1]){
    #|   path(ctx,[p,tag],ink,3,[5,4]);dot(ctx,p,ink,7)
    #|  }
    #| }
    #| ctx.save();ctx.textAlign='center';ctx.textBaseline='middle';ctx.font='bold 25px system-ui'
    #| for(const {tag:p,id,ink} of hits){
    #|  ctx.shadowBlur=25;ctx.shadowColor=ink;dot(ctx,p,ink+'44',34);ctx.shadowBlur=0
    #|  if(fleet&&selected===id){dot(ctx,p,'white',31);ctx.beginPath();ctx.arc(...p.slice(0,2),42,0,2*Math.PI);ctx.strokeStyle='white';ctx.lineWidth=2;ctx.stroke()}
    #|  dot(ctx,p,'#102531',26)
    #|  if(leader(id)){ctx.save();ctx.translate(p[0],p[1]);ctx.rotate(Math.PI/4);ctx.fillStyle=ink;ctx.fillRect(-18,-18,36,36);ctx.restore()}
    #|  else dot(ctx,p,ink,21)
    #|  ctx.fillStyle='#102531';ctx.fillText(id,p[0],p[1])
    #| }
    #| ctx.restore()
    #| el('top').setAttribute('aria-pressed',pitch===Math.PI/2)
    #| el('orbit').setAttribute('aria-pressed',pitch!==Math.PI/2)
    #|}
    #|const map=el('map')
    #|map.onpointerdown=e=>{map.setPointerCapture(e.pointerId);drag=[e.clientX,e.clientY,yaw,pitch]}
    #|map.onpointerup=e=>{
    #| if(!fleet||!drag||Math.hypot(e.clientX-drag[0],e.clientY-drag[1])>5)return
    #| const s=Math.min(map.clientWidth/(fleet?920:1330),map.clientHeight/(map.clientWidth<550?990:840)),x=700+(e.offsetX-map.clientWidth/2)/s,y=420+(e.offsetY-map.clientHeight/2)/s
    #| const hit=hits.slice().reverse().find(m=>Math.hypot(m.tag[0]-x,m.tag[1]-y)<30)
    #| if(hit)choose(hit.id)
    #|}
    #|map.onlostpointercapture=()=>drag=null
    #|map.onpointermove=e=>{
    #| if(!drag)return
    #| yaw=drag[2]+(e.clientX-drag[0])*.009
    #| pitch=Math.max(.02,Math.min(1.56,drag[3]+(e.clientY-drag[1])*.009));scene()
    #|}
    #|map.onwheel=e=>{e.preventDefault();zoom=Math.max(.45,Math.min(4,zoom*Math.exp(-e.deltaY*.001)));scene()}
    #|el('top').onclick=()=>{yaw=0;pitch=Math.PI/2;zoom=1;scene()}
    #|el('reset').onclick=el('orbit').onclick=()=>{[yaw,pitch]=home;zoom=1;scene()}
    #|
    #|el('expand').onclick=()=>document.fullscreenElement?document.exitFullscreen():map.parentElement.requestFullscreen()
    #|el('edges').onchange=scene
    #|el('collapse').onclick=()=>{
    #| const a=d.actual_volume
    #| const i=a.reduce((k,v,j)=>v!=null&&(k===-1||v<a[k])?j:k,-1)
    #| if(i>=0)seek(i)
    #|}
    #|function closest(){
    #| const bar=el('threshold'),limit=bar.valueAsNumber,n=d.nearest[frame]
    #| const count=ids.length*(ids.length-1)/2
    #| el('spacing').hidden=false
    #| el('nearest').textContent=n.a+' ↔ '+n.b+' · '+n.distance.toFixed(3)+' m'
    #| el('coverage').textContent='有效机对 '+n.valid+' / '+count+(n.valid<count?' · 仅统计可见飞机':'')
    #| const lows=d.nearest.filter(m=>m.distance<limit).length
    #| el('below').textContent=!(limit>0)?'输入正数设置分析阈值':(n.distance<limit?'当帧低于阈值 · ':'')+lows+' 帧低于阈值'
    #| el('below').style.color=n.distance<limit?pink:'#adc2dc'
    #| el('breach').disabled=!(limit>0&&lows)
    #|}
    #|el('threshold').oninput=()=>draw(frame)
    #|el('minimum').onclick=()=>seek(d.nearest.reduce((k,n,i)=>n.distance<d.nearest[k].distance?i:k,0))
    #|el('breach').onclick=()=>{
    #| for(let j=1;j<=last+1;j++){
    #|  const k=(frame+j)%(last+1)
    #|  if(d.nearest[k].distance<el('threshold').valueAsNumber)return seek(k)
    #| }
    #|}
    #|function present(i){return ids.filter(id=>d['raw'+id][i])}
    #|function series(){return d[el('measure').value+':'+selected]}
    #|function peakOf(a){
    #| let i=-1
    #| for(let j=0;j<a.length;j++)if(a[j]!=null&&(i<0||a[j]>a[i]+1e-12))i=j
    #| return i
    #|}
    #|function jump(all){
    #| let index=-1,robot=selected,value=-1
    #| for(const id of all?ids:[selected]){
    #|  const a=d[el('measure').value+':'+id]
    #|  if(!a)continue
    #|  const j=peakOf(a)
    #|  if(j>=0&&a[j]>value+1e-12){index=j;robot=id;value=a[j]}
    #| }
    #| if(index>=0){selected=robot;seek(index)}
    #|}
    #|el('peak').onclick=()=>jump(false)
    #|el('worst').onclick=()=>jump(true)
    #|
    #|
    #|const fmt=(v,n=2)=>v==null?'—':v.toFixed(n)
    #|const cm=v=>v==null?null:v*100
    #|function maximum(kind,i){
    #| const valid=ids.map(id=>d[kind+':'+id]?.[i]).filter(v=>v!=null)
    #| return valid.length?cm(Math.max(...valid)):null
    #|}
    #|const tracking=d.time.map((_,i)=>fleet?maximum('raw',i):d.direction?0:cm(d.measured[i]-d.target[i]))
    #|const missing=d.time.map((_,i)=>fleet&&present(i).length<ids.length)
    #|const stats=fleet?[
    #| ['aim','最大跟踪误差',tracking,'cm',mint],
    #| ['wave','最大留出残差',d.time.map((_,i)=>maximum('holdout',i)),'cm',purple],
    #| ['span','最近机距',d.nearest.map(n=>n.distance),'m',gold],
    #| ['cube','领机体积比',d.actual_volume,'',blue]
    #|]:[
    #| ['aim','全程位置 RMSE',null,'cm',mint],
    #| ['wave','间距偏差',tracking,'cm',purple],
    #| ['span','测量间距',d.measured,'m',gold],
    #| ['span','目标间距',d.target,'m',blue]
    #|]
    #|for(const [key,label,a,unit,ink] of stats){
    #| const card=document.createElement('div');card.className='stat';card.style.setProperty('--ink',ink)
    #| card.innerHTML='<div class="row">'+icon(key)+label+'</div><strong></strong><span class="unit">'+unit+'</span><small></small><canvas></canvas>'
    #| el('stats').append(card)
    #| const values=a?.filter(v=>v!=null)
    #| card.querySelector('small').textContent=!a?'当前对齐模式':values.length?'范围 '+fmt(Math.min(...values))+' – '+fmt(Math.max(...values)):'无有效样本'
    #|}
    #|document.querySelector('.lineIcon').innerHTML=icon('cube')
    #|function canvas(c){
    #| const w=c.clientWidth,h=c.clientHeight
    #| c.width=w*2;c.height=h*2
    #| const pen=c.getContext('2d');pen.scale(2,2);pen.font='12px Consolas'
    #| return [pen,w,h]
    #|}
    #|function trace(c,a,x,y,base,ink){
    #| const fill=c.createLinearGradient(0,0,0,base)
    #| fill.addColorStop(0,ink+'55');fill.addColorStop(1,ink+'03')
    #| let segment=[]
    #| function finish(){
    #|  if(!segment.length)return
    #|  path(c,segment,ink,2)
    #|  c.lineTo(segment.at(-1)[0],base);c.lineTo(segment[0][0],base);c.fillStyle=fill;c.fill()
    #|  if(segment.length===1)dot(c,segment[0],ink,2)
    #|  segment=[]
    #| }
    #| a.forEach((v,i)=>v==null?finish():segment.push([x(i),y(v)]));finish()
    #| if(a[frame]!=null){
    #|  const p=[x(frame),y(a[frame])]
    #|  dot(c,p,ink+'44',7);dot(c,p,ink,4);dot(c,p,'white',2)
    #| }
    #|}
    #|const frac=i=>(d.time[i]-d.time[0])/(d.time[last]-d.time[0]||1)
    #|function summary(){
    #| stats.forEach(([,label,a,unit,ink],i)=>{
    #|  const card=el('stats').children[i]
    #|  card.querySelector('strong').textContent=fmt(a?a[frame]:cm(d.rmse[mode]),unit==='m'||!unit?3:2)
    #|  if(!a)return
    #|  const [c,w,h]=canvas(card.querySelector('canvas'))
    #|  if(!w)return
    #|  const max=Math.max(.00001,...a),min=Math.min(0,...a)
    #|  trace(c,a,j=>6+frac(j)*(w-12),v=>h-6-(h-12)*(v-min)/(max-min),h,ink)
    #| })
    #|}
    #|function ticks(c,w,h,left,right){
    #| const n=Math.max(2,Math.floor((w-left-right)/95))
    #| c.fillStyle='#aabcce'
    #| for(let i=0;i<=n;i++){
    #|  c.textAlign=i===0?'left':i===n?'right':'center'
    #|  c.fillText(fmt(d.time[0]+(d.time[last]-d.time[0])*i/n,i===n?2:1)+' s',left+(w-left-right)*i/n,h-3)
    #| }
    #|}
    #|function chart(){
    #| const [c,w,h]=canvas(el('chart')),a=fleet?series().map(cm):d.measured
    #| const x=i=>43+frac(i)*(w-53),max=fleet?Math.max(.1,...a):Math.max(...a,...d.target)*1.1
    #| const y=v=>h-25-(h-39)*v/max
    #| for(let j=0;j<=3;j++){
    #|  const v=max*j/3
    #|  path(c,[[43,y(v)],[w-10,y(v)]],'#31415a',1,[4,4])
    #|  c.fillStyle='#adc1d8';c.fillText(fmt(v,max<1?2:1),1,y(v)+4)
    #| }
    #| ticks(c,w,h,43,10)
    #| path(c,[[x(frame),5],[x(frame),h-20]],'#d8ebff',1)
    #| if(!fleet)trace(c,d.target,x,y,h-25,gold)
    #| trace(c,a,x,y,h-25,mint)
    #|}
    #|function timeline(){
    #| const seriesValues=relations?historyValues:tracking
    #| el('events').innerHTML='<i style="color:var(--teal)">▰ '+(relations?from+' → '+to+' '+metric.selectedOptions[0].textContent:fleet?'最大跟踪误差':'间距偏差')+'</i>'+(missing.some(Boolean)?'<i style="color:var(--pink)">▰ 缺测</i>':'')
    #| const [c,w,h]=canvas(el('ruler')),max=Math.max(.00001,...seriesValues.map(Math.abs))
    #| const x=i=>6+(w-12)*frac(i)
    #| c.fillStyle='#1b2d43';c.fillRect(6,6,w-12,h-26)
    #| seriesValues.forEach((v,i)=>{
    #|  const size=(h-28)*Math.abs(v)/max
    #|  c.fillStyle=missing[i]?pink:mint
    #|  c.fillRect(x(i),h-20-(missing[i]?h-26:size),Math.max(1,((i<last?x(i+1):w-5)-x(i))*.86),missing[i]?h-26:size)
    #| })
    #| ticks(c,w,h,6,6)
    #| path(c,[[x(frame),4],[x(frame),h-16]],'white',2);dot(c,[x(frame),6],'white',5)
    #|}
    #|
    #|el('measure').onchange=()=>draw(frame)
    #|function details(){
    #| if(fleet){
    #|  for(const id of ids)el('robot'+id).setAttribute('aria-pressed',id===selected)
    #|  closest()
    #|  el('shapePanel').hidden=false
    #|  const rank=d.actual_rank[frame],vol=d.actual_volume[frame]
    #|  el('shape').textContent=rank==null?'领机缺测 · 暂停形变评估':
    #|    (rank<d.target_rank[frame]?'降维 · ':'')+'秩 '+rank+' / '+d.target_rank[frame]+'　体积比 '+vol.toFixed(3)+' / '+d.target_volume[frame].toFixed(3)+'　σ₃ '+d.actual_sigma3[frame].toFixed(3)
    #|  el('shape').style.color=rank==null||rank<3?'#ffbf78':'#cff2ea'
    #|  const point=d['raw'+selected][frame],role=leader(selected)?'领机':'跟随机'
    #|  el('coord').textContent=role+' '+selected+' · '+(point?'XYZ (m)  '+point.map(v=>v.toFixed(3)).join(' / '):'缺测')
    #|  const seen=present(frame),missing=ids.filter(id=>!seen.includes(id))
    #|
    #|  el('note').textContent=missing.length?'缺测 '+missing.join('、')+' · 不插值':''
    #|  el('source').textContent=d.flight?'JSONL 第 '+d.original[frame]+' 行':'estimate.csv · '+role+' '+selected+' · 行 '+(d.rows[frame][ids.indexOf(selected)]??'—')
    #|  el('series').hidden=false
    #|  el('residual').disabled=leader(selected)
    #|  if(leader(selected)&&el('measure').value==='holdout')el('measure').value='raw'
    #|  for(const id of ids){
    #|   const v=d[el('measure').value+':'+id]?.[frame]
    #|   const button=el('robot'+id)
    #|   button.lastChild.textContent=fmt(cm(v))
    #|   button.setAttribute('aria-label',(leader(id)?'领机 ':'跟随机 ')+id+' '+(v==null?'不可用':fmt(cm(v))+' 厘米'))
    #|  }
    #|  el('rosterUnit').textContent=(el('measure').value==='raw'?'跟踪误差':'留出残差')+' · cm'
    #|  const a=series(),v=a[frame]
    #|  el('metric').textContent=selected+' 号机 · '+el('measure').selectedOptions[0].textContent
    #|  el('gap').textContent=v==null?'不可用':(v*100).toFixed(2)+' cm'
    #|  const peak=peakOf(a)
    #|  el('peak').disabled=peak<0
    #|  if(peak>=0){
    #|   let end=peak
    #|   while(end<last&&a[end+1]!=null&&Math.abs(a[end+1]-a[peak])<=1e-12)end++
    #|   el('peakLabel').textContent='峰值 '+(a[peak]*100).toFixed(2)+' cm · '+d.time[peak].toFixed(2)+(peak===end?'':' – '+d.time[end].toFixed(2))+' s'
    #|
    #|  }else el('peakLabel').textContent='缺少有效样本'
    #|  return
    #| }
    #| el('peakLabel').textContent='间距 (m)　━ 目标 '+fmt(d.target[frame])+'　'
    #| const measurement=document.createElement('span');measurement.style.color=mint
    #| measurement.textContent='━ 测量 '+fmt(d.measured[frame]);el('peakLabel').append(measurement)
    #| el('note').textContent=d.direction?'B 绕 A 转过 90°，两机间距始终为 1 m。':mode==='individual'?'分别平移后，位置误差消失，原始间距仍然偏大。':'两机向相反方向偏移，共同刚体变换无法消除间距偏差。'
    #| el('gap').textContent=((d.measured[frame]-d.target[frame])*100).toFixed(1)+' cm'
    #| el('source').textContent='estimate.csv · A 第 '+d.rows[frame][0]+' 行，B 第 '+d.rows[frame][1]+' 行'
    #|
    #|}
    #|function draw(i){
    #| frame=Math.max(0,Math.min(last,i));slider.value=frame
    #| el('time').textContent=fmt(d.time[frame])+' s'
    #| el('count').textContent='第 '+(frame+1)+' / '+(last+1)+' 帧'
    #| if(relations){paintRelations();if(fleet)closest()}else{details();scene();chart()}timeline();summary()
    #|}
    #|function stop(){playing=false;cancelAnimationFrame(timer);el('play').textContent='▶ 播放'}
    #|let timer=0
    #|function tick(now){
    #| if(!playing)return
    #| clock+=(now-prev)*Number(el('rate').value)/1000;prev=now
    #| let i=frame
    #| while(i<last&&d.time[i+1]<=clock)i++
    #| if(frame!==i)draw(i)
    #| if(i===last)stop();else timer=requestAnimationFrame(tick)
    #|}
    #|function seek(i){stop();draw(i)}
    #|el('play').onclick=()=>{
    #| if(playing)return stop()
    #| if(frame===last)draw(0)
    #| playing=true;clock=d.time[frame];prev=performance.now();el('play').textContent='暂停';timer=requestAnimationFrame(tick)
    #|}
    #|el('back').onclick=()=>seek(frame-1);el('next').onclick=()=>seek(frame+1)
    #|const scrub=el('scrub')
    #|function scrubTo(e){
    #| const f=(e.clientX-scrub.getBoundingClientRect().left-6)/(scrub.clientWidth-12)
    #| seek(nearestFrame(f))
    #|}
    #|scrub.onpointerdown=e=>{scrub.setPointerCapture(e.pointerId);slider.focus({preventScroll:true});scrubTo(e)}
    #|scrub.onpointermove=e=>{if(scrub.hasPointerCapture(e.pointerId))scrubTo(e)}
    #|slider.oninput=()=>seek(Number(slider.value))
    #|
    #|function sample(e){
    #| return nearestFrame((e.offsetX-43)/(e.target.clientWidth-53))
    #|}
    #|function nearestFrame(f){
    #| return d.time.reduce((best,t,i)=>Math.abs(frac(i)-f)<Math.abs(frac(best)-f)?i:best,0)
    #|}
    #|el('chart').onclick=e=>seek(sample(e))
    #|el('chart').onpointermove=e=>{
    #| const i=sample(e),hint=el('hint')
    #| hint.textContent=fmt(d.time[i])+' s · '+(fleet?fmt(cm(series()[i]))+' cm':fmt(d.measured[i])+' m')
    #| hint.style.display='block';hint.style.top='0';hint.style.left=Math.max(0,Math.min(e.offsetX+8,e.target.clientWidth-hint.offsetWidth))+'px'
    #|}
    #|el('chart').onpointerleave=()=>el('hint').style.display='none'
    #|document.onkeydown=e=>{
    #| if(e.target!==document.body)return
    #| if(e.code==='Space'){e.preventDefault();el('play').click()}
    #| if(e.key==='ArrowLeft')seek(frame-1)
    #| if(e.key==='ArrowRight')seek(frame+1)
    #|}
    #|function switchMode(name){
    #| mode=name
    #| for(const b of document.querySelectorAll('[data-mode]'))b.setAttribute('aria-pressed',b.dataset.mode===mode)
    #| draw(frame)
    #|}
    #|for(const b of document.querySelectorAll('[data-mode]'))b.onclick=()=>switchMode(b.dataset.mode)
    #|let relations=!!d.direction,from=fleet&&!d.flight?"2":ids[0],to=fleet&&!d.flight?"9":ids[1],az=-.46,tilt=.72
    #|const metric=el('pairMetric'),unit=()=>metric.value==='angle'?'°':'cm'
    #|if(d.direction){metric.value='position';el('explain').hidden=false}
    #|if(fleet){
    #| metric.options[1].textContent='世界系向量误差 · cm'
    #| metric.options[2].disabled=true
    #|}
    #|el('basis').textContent=fleet?'向量使用世界坐标系。'+(d.flight?'参考取各机跟踪目标，与按领机计划推算的间距口径不同。':'缺测处显示 —。'):'从行机器人看列机器人，使用原始位姿。'
    #|const diff=(b,a)=>b.map((v,i)=>v-a[i])
    #|function relation(a,b,i){
    #| const p=d['raw'+a][i],q=d['raw'+b][i]
    #| if(!p||!q)return null
    #| const r=d[a+'|'+b]?.[i]
    #| const actual=r?r.actual:diff(q,p),target=r?r.target:diff(d['ref'+b][i],d['ref'+a][i])
    #| const distance=Math.abs(Math.hypot(...actual)-Math.hypot(...target))
    #| return {actual,target,distance:distance<1e-12?0:100*distance,position:100*(r?r.position:Math.hypot(...diff(actual,target))),angle:r?.angle}
    #|}
    #|const valueAt=(a,b,i)=>relation(a,b,i)?.[metric.value]??null
    #|const cells=[],table=document.createElement('table')
    #|el('cells').append(table);el('cells').classList.toggle('pair',!fleet)
    #|const heading=(row,text)=>{const th=document.createElement('th');th.textContent=text;row.append(th)}
    #|const topRow=table.insertRow()
    #|for(const id of ['↘',...ids])heading(topRow,id)
    #|for(const a of ids){
    #| const row=table.insertRow();heading(row,a)
    #| for(const b of ids){
    #|  const td=row.insertCell()
    #|  if(a===b){td.textContent='·';continue}
    #|  const button=document.createElement('button')
    #|  button.onclick=()=>{from=a;to=b;refreshPair()}
    #|  td.append(button);cells.push({a,b,button})
    #| }
    #|}
    #|let historyValues=[],peakIndex=-1
    #|function refreshPair(){
    #| historyValues=d.time.map((_,i)=>valueAt(from,to,i))
    #| peakIndex=peakOf(historyValues)
    #| el('pairPeak').textContent=peakIndex<0?'无有效帧':'峰值 '+fmt(historyValues[peakIndex])+' '+unit()+' · '+fmt(d.time[peakIndex])+' s'
    #| el('pairJump').disabled=peakIndex<0
    #| if(relations){paintRelations();timeline()}
    #|}
    #|metric.onchange=refreshPair
    #|el('pairJump').onclick=()=>seek(peakIndex)
    #|el('relativePlot').onclick=e=>seek(sample(e))
    #|function paintRelations(){
    #| const limit=metric.value==='angle'?90:metric.value==='position'?150:50
    #| el('heatScale').textContent='色阶 0 – '+limit+' '+unit()
    #| for(const {a,b,button} of cells){
    #|  const v=valueAt(a,b,frame)
    #|  button.textContent=fmt(v,fleet?1:2)
    #|  button.setAttribute('aria-label',a+' → '+b+' '+(v==null?'缺测':fmt(v)+' '+unit()))
    #|  button.setAttribute('aria-pressed',a===from&&b===to)
    #|  button.style.background=v==null?'#142132':'hsl('+(188-182*Math.sqrt(Math.min(1,v/limit)))+' 58% 26%)'
    #| }
    #| const r=relation(from,to,frame)
    #| el('pairTitle').textContent=from+' → '+to+' · '+(fleet?'世界系':from+' 机体系')
    #| el('pairValue').textContent=fmt(historyValues[frame])+' '+unit()
    #| el('readings').textContent=r?'间距误差 '+fmt(r.distance)+' cm　向量误差 '+fmt(r.position)+' cm　旋转 '+(r.angle==null?'不可用':fmt(r.angle)+'°'):'当前机对缺测'
    #| el('pairRows').textContent=d.flight?'JSONL 第 '+d.original[frame]+' 行':'estimate.csv　'+[from,to].map(id=>id+' 行 '+(d.rows[frame][ids.indexOf(id)]??'—')).join('　')
    #| vectors()
    #| const [c,w,h]=canvas(el('relativePlot')),max=Math.max(.1,...historyValues)
    #| const x=i=>43+frac(i)*(w-53),y=v=>h-25-(h-40)*v/max
    #| for(const t of [0,.5,1]){
    #|  path(c,[[43,y(t*max)],[w-10,y(t*max)]],'#31415a',1)
    #|  c.fillStyle='#adc1d8';c.fillText(fmt(t*max,max<1?2:1),0,y(t*max)+3)
    #| }
    #| ticks(c,w,h,43,10);trace(c,historyValues,x,y,h-25,mint)
    #| path(c,[[x(frame),4],[x(frame),h-20]],'white',1)
    #|}
    #|function vectors(){
    #| const [c,w,h]=canvas(el('vectors')),r=relation(from,to,frame)
    #| if(!r)return
    #| const origin=[w/2,h/2],length=Math.max(.001,Math.hypot(...r.target),Math.hypot(...r.actual))
    #| const size=Math.min(w,h)*.4/length
    #| function projectVector([x,y,z]){
    #|  const u=x*Math.cos(az)-y*Math.sin(az),v=x*Math.sin(az)+y*Math.cos(az)
    #|  return [w/2+size*u,h/2-size*(v*Math.sin(tilt)+z*Math.cos(tilt))]
    #| }
    #| for(let k=-5;k<=5;k++){
    #|  for(const swap of [false,true])path(c,[-length,length].map(s=>projectVector(swap?[s,k*length/5,0]:[k*length/5,s,0])),'#5380a54a',1)
    #| }
    #| for(let i=0;i<3;i++){
    #|  const p=projectVector([0,1,2].map(j=>i===j?length:0))
    #|  path(c,[origin,p],'#879eba',1,[3,5]);c.fillStyle='#c7d6ec';c.fillText('XYZ'[i],p[0]+4,p[1]-5)
    #| }
    #| const t=projectVector(r.target),a=projectVector(r.actual)
    #| path(c,[t,a],pink,2,[5,4])
    #| for(const [p,ink,width] of [[t,gold,6],[a,mint,3]]){
    #|  path(c,[origin,p],ink,width)
    #|  const angle=Math.atan2(p[1]-origin[1],p[0]-origin[0])
    #|  if(Math.hypot(p[0]-origin[0],p[1]-origin[1])>10){
    #|   for(const b of [-.45,.45])path(c,[p,[p[0]-12*Math.cos(angle+b),p[1]-12*Math.sin(angle+b)]],ink,width)
    #|  }
    #| }
    #| dot(c,origin,'white',4)
    #| c.fillStyle='#c8d9eb';c.fillText('拖动旋转 · 轴长 '+fmt(length)+' m',6,h-6)
    #|}
    #|let orbitStart=null
    #|el('vectors').onpointerdown=e=>{e.target.setPointerCapture(e.pointerId);orbitStart=[e.clientX,e.clientY,az,tilt]}
    #|el('vectors').onlostpointercapture=()=>orbitStart=null
    #|el('vectors').onpointermove=e=>{
    #| if(!orbitStart)return
    #| az=orbitStart[2]+(e.clientX-orbitStart[0])*.012
    #| tilt=Math.max(-1.57,Math.min(1.57,orbitStart[3]+(e.clientY-orbitStart[1])*.012))
    #| vectors()
    #|}
    #|el('vectorReset').onclick=()=>{az=-.46;tilt=.72;vectors()}
    #|function view(on){
    #| relations=on
    #| el('relations').hidden=!on;el('trajectory').hidden=on
    #| el('pairView').setAttribute('aria-pressed',on)
    #| el('pathView').setAttribute('aria-pressed',!on)
    #| draw(frame)
    #|}
    #|el('pairView').onclick=()=>view(true)
    #|el('pathView').onclick=()=>view(false)
    #|refreshPair()
    #|if(fleet&&!d.flight){el('measure').value='holdout';jump(true)}
    #|else frame=d.direction?120:Math.round(last*.4)
    #|view(relations)
    #|switchMode(mode)
    #|const observer=new ResizeObserver(()=>draw(frame))
    #|for(const canvasId of ['map','chart','ruler','vectors'])observer.observe(el(canvasId))
    #|</script></html>
  html
  .replace_all(old="__BRAND__", new=studio_brand())
  .replace_all(old="__THEME__", new=studio_theme())
  .replace_all(old="__DATA__", new=data.stringify())
}
