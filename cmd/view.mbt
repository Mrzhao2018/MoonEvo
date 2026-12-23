///|
fn render_page(data : Json) -> String {
  let html =
    #|<!doctype html>
    #|<html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
    #|<link rel="icon" href="data:,"><title>MoonEvo Studio · 轨迹回放</title>
    #|<style>
    #|*{box-sizing:border-box}body{margin:0;background:#edf1f2;color:#163140;font:14px/1.5 system-ui,sans-serif;font-variant-numeric:tabular-nums}
    #|main{max-width:1300px;padding:14px 22px;margin:auto}header,.row,nav,footer{display:flex;align-items:center;gap:8px;flex-wrap:wrap}
    #|header,.between{justify-content:space-between}header{margin-bottom:14px}header b{font-size:22px;letter-spacing:-.8px}b i{font-weight:400;color:#4e737e}
    #|small,.sub{font-size:12px;color:#57717d}button,select{border:1px solid #d1dfe3;border-radius:7px;background:#fff;color:inherit;font:inherit;cursor:pointer;padding:7px 12px}
    #|button:hover,select:hover{border-color:#11a095}button[aria-pressed=true],#play{background:#116960;color:white;border-color:#116960}
    #|section{display:grid;grid-template-columns:1.85fr 1fr;gap:15px}
    #|article,footer{border-radius:15px;background:white;border:1px solid #dce5e8;padding:16px;min-width:0}
    #|[hidden]{display:none!important}.scene{background:#102531;color:#d7ebee;display:flex;flex-direction:column;justify-content:space-between;border:0}
    #|.scene button{color:#afc8d1;background:transparent;border-color:#36505c;font-size:12px}.scene button[aria-pressed=true]{background:#335665;color:white}
    #|canvas{width:100%;display:block}#map{cursor:grab;touch-action:none}#map:active{cursor:grabbing}#chart{cursor:crosshair}
    #|footer,#spacing{margin-top:12px}input[type=range]{flex:1;min-width:90px;accent-color:#116960}
    #|h2{font-size:16px;margin:0}strong{display:block;font:600 32px/1.5 system-ui}hr{border:0;border-top:1px solid #e1e8ea;margin:16px 0}
    #|#note{color:#506774;margin:4px 0}#legend{font-size:13px}.scene small{color:#98b4c2}
    #|@media(max-width:850px){section{grid-template-columns:1fr}main,article,footer{padding:12px}button{padding:6px 9px}}
    #|#roster{display:grid;grid-template-columns:repeat(5,1fr);gap:5px}
    #|#roster button{padding:4px;font-size:13px}#roster button:disabled{opacity:.45}
    #|#coord{display:block;margin-top:6px}#legend span{margin-right:12px}
    #|</style>
    #|<main><header><b>◒ MoonEvo <i>Studio</i></b><span id="title">双机轨迹 · 合成实验</span></header>
    #|<section><article class="scene">
    #|<div class="row between"><h2>空间轨迹 <small> / m</small></h2><nav id="camera"><button id="orbit">3D</button><button id="top">俯视 XY</button><button id="reset">复位</button></nav></div>
    #|<canvas width="1400" height="840" id="map" aria-label="三维轨迹，拖动旋转，滚轮缩放"></canvas>
    #|<div class="row between" id="shapePanel" hidden><label><input type="checkbox" checked id="edges"> 队形连线</label><button id="collapse">最低体积比</button><span id="shape"></span></div>
    #|<div class="row between"><span id="legend">● 飞机 A　● 飞机 B　┄ 参考</span><small>拖动旋转 · 滚轮缩放</small></div>
    #|</article><article>
    #|<nav id="modes"><button data-mode="raw">原始</button><button data-mode="individual">逐机对齐</button><button data-mode="shared">共享对齐</button></nav>
    #|<div hidden id="roster"></div><small id="coord"></small><hr><small id="label">全时段位置 RMSE</small><strong id="rmse"></strong><p id="note"></p>
    #|<hr><div class="row between"><h2 id="metric">原始间距误差</h2><b id="gap"></b></div>
    #|<div class="row" id="series" hidden><select id="measure" aria-label="误差指标"><option value="raw">目标跟踪</option><option id="residual" value="holdout">仿射留出</option></select><button id="peak">定位峰值</button><button id="worst">全队最大</button></div>
    #|<small id="peakLabel"></small>
    #|<canvas id="chart" width="800" height="290" aria-label="点击曲线跳转"></canvas>
    #|<small id="source"></small>
    #|</article></section>
    #|<article id="spacing" hidden class="row between">
    #| <div><h2>最近机对 <span id="nearest"></span></h2><small id="coverage"></small></div>
    #| <label>间距提醒 (m) <input style="width:85px;padding:7px" id="threshold" type="number" min="0" step="any" placeholder="未设置"></label>
    #| <span id="below" role="status"></span><button id="minimum">最小间距</button><button id="breach">下一次低于阈值</button>
    #|</article>
    #|<footer><button id="play">播放</button><button id="back" aria-label="上一帧">◀</button><button id="next" aria-label="下一帧">▶</button>
    #|<input id="slider" aria-label="时间轴" type="range" min="0" step="1" value="0">
    #|<output id="time"></output><select id="rate" aria-label="播放速度"><option value=".5">0.5×</option><option value="1" selected>1×</option><option value="2">2×</option></select></footer></main>
    #|<script>
    #|const d=__DATA__, el=id=>document.getElementById(id), slider=el('slider'), last=d.time.length-1
    #|const ctx=el('map').getContext('2d'), g=el('chart').getContext('2d')
    #|const fleet=d.ids.length>2
    #|let frame=0,mode=fleet?'raw':'shared',yaw=-.55,pitch=.78,zoom=1,drag=null,playing=false,prev=0,clock=0
    #|slider.max=last
    #|const colors=['#5ce3c3','#ffae6c'], ids=d.ids
    #|let center=[0,0,0],scale=320
    #|let selected=fleet?ids.find(id=>!d.leaders.includes(id)):ids[0],hits=[]
    #|const leader=id=>fleet&&d.leaders.includes(id)
    #|function choose(id){selected=id;draw(frame)}
    #|if(fleet){
    #| el('roster').hidden=false
    #| for(const id of ids){
    #|  const button=document.createElement('button')
    #|  button.textContent=(leader(id)?'◆ ':'● ')+id
    #|  button.setAttribute('aria-label',(leader(id)?'领机 ':'跟随机 ')+id)
    #|  button.id='robot'+id;button.onclick=()=>choose(id)
    #|  el('roster').appendChild(button)
    #| }
    #| el('title').textContent=d.flight?'十机轨迹 · 本地实验':'十机轨迹 · 合成实验'
    #| el('label').textContent='当前帧可用位置'
    #| el('modes').hidden=true
    #| el('metric').textContent='测量覆盖'
    #| el('legend').innerHTML='<span style="color:#ffae6c">◆ 领机</span><span style="color:#5ce3c3">● 跟随机</span>虚线目标 / 实线测量 · 短引线指向位置'
    #|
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
    #|  scale=315/radius
    #| }
    #| ctx.clearRect(0,0,1400,840)
    #| ctx.font='23px system-ui'
    #| const floor=fleet?0:-.32
    #| for(let k=-2;k<=2;k+=.5){
    #|  for(const swap of [false,true]){
    #|   path(ctx,[-2,2].map(v=>project(swap?[v,k,floor]:[k,v,floor])),k===0?'#496878':'#243f4d',1.6)
    #|  }
    #| }
    #| const origin=project([0,0,0])
    #| for(const [i,axis] of ['X','Y','Z'].entries()){
    #|  if(i===2 && pitch===Math.PI/2)continue
    #|  const a=[0,0,0];a[i]=i===2?.8:1.32
    #|  const p=project(a);path(ctx,[origin,p],'#7897a4',2,[4,6]);ctx.fillStyle='#bbd0d7';ctx.fillText(axis,p[0]+6,p[1]-5)
    #| }
    #| if(fleet&&el('threshold').valueAsNumber>d.nearest[frame].distance){
    #|  const n=d.nearest[frame]
    #|  path(ctx,[n.a,n.b].map(id=>project(d['raw'+id][frame])),'#ff536e',8)
    #| }
    #| if(fleet&&el('edges').checked){
    #|  for(const kind of ['ref','raw']){
    #|   const vertices=d.leaders.map(id=>d[kind+id][frame])
    #|   if(vertices.some(p=>!p))continue
    #|   for(let j=0;j<4;j++)for(let k=j+1;k<4;k++){
    #|    path(ctx,[project(vertices[j]),project(vertices[k])],kind==='ref'?'#adc4d5':'#f4b165',3,kind==='ref'?[8,9]:[])
    #|   }
    #|  }
    #| }
    #| const markers=[]
    #| ids.forEach((id,j)=>{
    #|  const ink=fleet?(leader(id)?colors[1]:colors[0]):colors[j%colors.length],track=d[mode+id],ref=d['ref'+id]
    #|  if(!fleet)path(ctx,ref.map(project),'#a4bbc5',3,[9,10])
    #|  if(!fleet)path(ctx,track.map(p=>p&&project(p)),ink+'77',3)
    #|  path(ctx,track.slice(Math.max(0,frame-32),frame+1).map(p=>p&&project(p)),ink,6)
    #|  if(!track[frame])return
    #|  const p=project(track[frame]),q=project(ref[frame])
    #|  dot(ctx,q,'#d5e7ec',7);path(ctx,[p,q],'#e0edf1',2)
    #|  markers.push({p,id,ink})
    #| })
    #| if(!fleet&&markers.length===2)path(ctx,markers.map(m=>m.p),'#9fb5bc')
    #| hits=placeLabels(markers.sort((a,b)=>a.p[2]-b.p[2]))
    #| for(const {p,tag,ink} of hits){
    #|  if(tag[0]!==p[0]||tag[1]!==p[1]){
    #|   path(ctx,[p,tag],ink,3,[5,4]);dot(ctx,p,ink,7)
    #|  }
    #| }
    #| ctx.save();ctx.textAlign='center';ctx.textBaseline='middle';ctx.font='bold 22px system-ui'
    #| for(const {tag:p,id,ink} of hits){
    #|  dot(ctx,p,ink+'33',32)
    #|  if(fleet&&selected===id)dot(ctx,p,'white',30)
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
    #| const x=e.offsetX*1400/map.clientWidth,y=e.offsetY*840/map.clientHeight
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
    #|el('reset').onclick=el('orbit').onclick=()=>{yaw=-.55;pitch=.78;zoom=1;scene()}
    #|const X=t=>40+710*(t-d.time[0])/(d.time[last]-d.time[0])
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
    #| el('below').style.color=n.distance<limit?'#b82b41':'#476670'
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
    #|function chartSeries(a,top,ink){
    #| const y=v=>220-162*v/top
    #| path(g,a.map((v,j)=>v==null?null:[X(d.time[j]),y(v)]),ink,4)
    #| if(a[frame]!=null)dot(g,[X(d.time[frame]),y(a[frame])],ink,9)
    #| g.fillStyle=ink;g.fillText((top*100).toFixed(1)+' cm',40,34)
    #| path(g,[[40,225],[750,225]],'#c4d2d6',1)
    #|}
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
    #|  el('rmse').textContent=seen.length+' / '+ids.length
    #|  el('note').textContent=missing.length?'缺测 ID '+missing.join('、')+'，轨迹中断，不插值。':'当前快照包含所有机器人位置。'
    #|  el('gap').textContent=(100*seen.length/ids.length).toFixed(0)+'%'
    #|  el('source').textContent=d.flight?'JSONL 第 '+d.original[frame]+' 行':'estimate.csv · '+role+' '+selected+' · 行 '+(d.rows[frame][ids.indexOf(selected)]??'—')
    #|  el('series').hidden=false
    #|  el('residual').disabled=leader(selected)
    #|  if(leader(selected)&&el('measure').value==='holdout')el('measure').value='raw'
    #|  const a=series(),v=a[frame],top=Math.max(.01,...a)
    #|  el('metric').textContent='当帧误差 · '+selected
    #|  el('gap').textContent=v==null?'不可用':(v*100).toFixed(2)+' cm'
    #|  const peak=peakOf(a)
    #|  el('peak').disabled=peak<0
    #|  if(peak>=0){
    #|   let end=peak
    #|   while(end<last&&a[end+1]!=null&&Math.abs(a[end+1]-a[peak])<=1e-12)end++
    #|   el('peakLabel').textContent='峰值 '+(a[peak]*100).toFixed(2)+' cm · '+d.time[peak].toFixed(2)+(peak===end?'':' – '+d.time[end].toFixed(2))+' s'
    #|   const start=X(d.time[peak])
    #|   g.fillStyle='#ffdfb5';g.fillRect(start,44,Math.max(3,X(d.time[end])-start),180)
    #|  }else el('peakLabel').textContent='缺少有效样本'
    #|  chartSeries(a,top,'#137d79')
    #|  return
    #| }
    #| el('rmse').textContent=(d.rmse[mode]*100).toFixed(2)+' cm'
    #| el('note').textContent=mode==='individual'?'分别平移后，位置误差消失，原始间距仍然偏大。':'两机向相反方向偏移，共同刚体变换无法消除间距偏差。'
    #| el('gap').textContent=((d.measured[frame]-d.target[frame])*100).toFixed(1)+' cm'
    #| el('source').textContent='estimate.csv · A 第 '+d.rows[frame][0]+' 行，B 第 '+d.rows[frame][1]+' 行'
    #| for(const [a,color,label] of [[d.measured,'#137d79','测量'],[d.target,'#be5921','参考']]){
    #|  const y=v=>225-440*(v-.9)
    #|  path(g,a.map((v,j)=>[X(d.time[j]),y(v)]),color,4)
    #|  dot(g,[X(d.time[frame]),y(a[frame])],color,9);g.fillStyle=color;g.fillText(label+' '+a[frame].toFixed(2)+' m',40,y(a[frame])-18)
    #| }
    #|}
    #|function draw(i){
    #| frame=Math.max(0,Math.min(last,i));slider.value=frame
    #| el('time').textContent=d.time[frame].toFixed(2)+' s · '+(frame+1)+' / '+(last+1)
    #| scene();g.clearRect(0,0,800,290);g.font='25px system-ui'
    #| const x=X(d.time[frame]);path(g,[[x,25],[x,230]],'#95adb6',2)
    #| details()
    #| g.fillStyle='#587381';g.fillText(d.time[0]+' s',40,270);g.fillText(d.time[last].toFixed(1)+' s',663,270)
    #|}
    #|function stop(){playing=false;cancelAnimationFrame(timer);el('play').textContent='播放'}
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
    #|slider.oninput=()=>seek(Number(slider.value))
    #|el('chart').onclick=e=>{
    #| const x=800*e.offsetX/e.target.clientWidth
    #| seek(d.time.reduce((best,t,i)=>Math.abs(X(t)-x)<Math.abs(X(d.time[best])-x)?i:best,0))
    #|}
    #|function switchMode(name){
    #| mode=name
    #| for(const b of document.querySelectorAll('[data-mode]'))b.setAttribute('aria-pressed',b.dataset.mode===mode)
    #| draw(frame)
    #|}
    #|for(const b of document.querySelectorAll('[data-mode]'))b.onclick=()=>switchMode(b.dataset.mode)
    #|switchMode(mode)
    #|</script></html>
  html.replace_all(old="__DATA__", new=data.stringify())
}
