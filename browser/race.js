// One worker request produces the fitted paths and score series together.
const racePalette=['#ffce7b','#46ead1','#b49aff','#ff809b','#6fbaff']
const raceNames={raw_m:'原始位置',raw_deg:'原始旋转',ape_m:'位置 APE',ape_deg:'旋转 APE',rpe_m:'平移 RPE',rpe_deg:'旋转 RPE',scaled_rpe_m:'尺度校正 RPE'}
const raceExample=el('raceExample'),raceFit=el('raceFit'),raceMetric=el('raceMetric')
let race=null,raceWorker=null,raceLocal=null,raceAnimation=0
if(publicTracks){
  document.querySelector('[data-work=race]').textContent='算法对比 · KITTI'
  raceExample.add(new Option('KITTI 00 · 城市道路','kitti'),0)
  raceExample.value='kitti'
}
for(const id of ['raceRefType','raceEstType']){
  for(const v of ['tum','csv','kitti','euroc'])el(id).add(new Option(v.toUpperCase(),v))
}
function raceInputs(source){
  if(source==='local')return raceLocal
  if(source==='kitti')return {format:'kitti',estimate_format:'kitti',reference:publicTracks.kitti,
    algorithms:[{label:'ORB',text:publicTracks.orb},{label:'S-PTAM',text:publicTracks.sptam}]}
  const {reference}=slamExample()
  const make=(gain,slip,gap)=>reference.split('\n').map((s,i)=>{
    if(gap&&i>=278&&i<=322)return ''
    const [t,x,y,z,...q]=s.split(' ').map(Number)
    const b=t>12&&t<18?Math.sin((t-12)*Math.PI/6)**2:0
    return [t,gain*x+slip*b,gain*y-slip*b,gain*z,...q].join(' ')
  }).filter(Boolean).join('\n')
  return {format:'tum',estimate_format:'tum',reference,algorithms:[
    {label:'A · 连续跟踪',text:make(1.03,.42,false)},
    {label:'B · 局部缺测',text:make(1.12,.05,true)}]}
}
el('raceImport').onclick=()=>el('raceDialog').showModal()
el('raceLoad').onclick=async()=>{
  const btn=el('raceLoad')
  btn.disabled=true
  try{
    const ref=el('raceRef').files[0],files=[...el('raceEst').files]
    if(!ref||files.length<2||files.length>4)throw Error('请选择一份参考和 2–4 份估计轨迹。')
    if([ref,...files].some(f=>f.size>16*1024*1024))throw Error('每份文件不得超过 16 MiB。')
    const read=async f=>new TextDecoder('utf-8',{fatal:true}).decode(await f.arrayBuffer())
    const request={format:el('raceRefType').value,estimate_format:el('raceEstType').value,
      tolerance_ns:el('raceTol').value.trim(),reference:await read(ref),
      algorithms:await Promise.all(files.map(async f=>({label:f.name,text:await read(f)})))}
    if(!el('raceDialog').open)return
    raceLocal=request
    if(!raceExample.querySelector('[value=local]'))raceExample.add(new Option('本地轨迹','local'))
    raceExample.value='local'
    set('raceError','');el('raceDialog').close();startRace()
  }catch(e){set('raceError',e.message)}finally{btn.disabled=false}
}
function raceStop(){
  cancelAnimationFrame(raceAnimation);raceAnimation=0;set('racePlay','▶ 播放')
}
function leaveRace(){raceStop();raceWorker?.terminate();raceWorker=null}
function enterRace(){if(!race)startRace();else paintRace()}
function startRace(){
  leaveRace()
  const source=raceExample.value,alignment=raceFit.value
  const keep=race?.source===source&&(source!=='local'||race.local===raceLocal)?race.i:null
  race=null
  el('raceView').hidden=true;el('raceSave').disabled=true
  set('raceTitle',source==='kitti'?'KITTI 00  /  ORB 与 S-PTAM':source==='local'?'本地轨迹对比':'回环漂移与跟踪中断')
  const request={...raceInputs(source),alignment}
  const requestLocal=raceLocal
  const w=raceWorker=new Worker(workerUrl)
  const state=el('raceState')
  state.classList.remove('error')
  state.textContent='正在计算共同拟合点与逐帧误差…'
  w.onerror=e=>finish({error:e.message})
  w.onmessage=e=>finish(e.data)
  w.postMessage(request)
  function finish(result){
    if(w!==raceWorker)return
    w.terminate();raceWorker=null
    if(result.error){
      state.classList.add('error')
      state.textContent='对比失败 · '+result.error+'。请检查文件与配对参数。共同点不足时可切换到原始轨迹。'
      return
    }
    const {race:r,truth,positions}=result
    const times=r.times_ns.map(t=>Number(BigInt(t)-BigInt(r.times_ns[0]))/1e9)
    race={source,local:source==='local'?requestLocal:null,r,times,n:times.length,i:keep??0,tracks:[truth,...positions],visible:[true,...positions.map(()=>true)]}
    el('raceView').hidden=false;el('raceSave').disabled=false
    el('raceSeek').max=times.length-1
    const info=source==='kitti'||request.format==='kitti'?'名义 10 Hz · 按行配对':source==='loop'?'20 Hz · B 在回环附近缺测 45 帧':'参考轴一对一 · 容差 '+r.tolerance_ns+' ns'
    state.textContent=info+'　/　'+r.times_ns.length.toLocaleString()+' 参考帧　/　'+(alignment==='none'?'未配准':r.fit_times_ns.length.toLocaleString()+' 个共同拟合点')
    set('raceGeometry','轨迹叠加 · '+raceFit.selectedOptions[0].text.split(' · ')[0])
    const legend=el('raceLegend')
    legend.replaceChildren()
    ;['参考',...r.labels].forEach((label,j)=>{
      const b=part(legend,'button',(j?'━ ':'┅ ')+label)
      b.style.color=racePalette[j];b.setAttribute('aria-pressed','true')
      b.title='切换轨迹显示 · '+label
      b.onclick=()=>{race.visible[j]=!race.visible[j];b.setAttribute('aria-pressed',race.visible[j]);paintRace()}
    })
    raceMetric.replaceChildren()
    for(const [key,m] of Object.entries(r.metrics)){
      const option=new Option(raceNames[key],key)
      option.disabled=m.runs.every(s=>!s.available.valid)
      raceMetric.add(option)
    }
    raceMetric.value=alignment==='none'?'raw_m':'ape_m'
    raceCamera();raceScore(keep===null)
  }
}
raceFit.onchange=raceExample.onchange=startRace
raceMetric.onchange=()=>raceScore(false)
el('raceSave').onclick=()=>download('comparison-tracks.json',JSON.stringify({...race.r,analysis:{metric:raceMetric.value,segments:race.segments,quartiles:race.quartiles}}))
function raceScore(jump){
  raceStop()
  const {r}=race,m=r.metrics[raceMetric.value]
  race.m=m
  const unit=m.unit==='m'?'m':'°'
  race.unit=unit
  race.max=Math.max(0,...m.runs.map(x=>x.available.maximum||0))
  let max=-1
  race.peak=-1
  for(const i of m.common_indices)for(const run of m.runs)if(run.values[i]>max){max=run.values[i];race.peak=i}
  if(jump&&race.peak>=0)race.i=race.peak
  el('racePeak').disabled=race.peak<0
  const count=m.common_indices.length,total=m.runs[0].available.total
  set('raceSupport',count.toLocaleString()+' / '+total.toLocaleString()+' 共同有效样本　·　'+unit)
  const holder=el('raceScores')
  holder.replaceChildren()
  const scale=Math.max(1e-10,...m.runs.map(s=>s.common.rmse||0))
  const ranked=m.runs.map((s,j)=>({...s,j})).sort((a,b)=>a.common.rmse-b.common.rmse)
  for(const {j,label,available,coverage,common} of ranked){
    const card=part(holder,'div','');card.className='labScore'
    const row=part(card,'div','');row.className='row between'
    const c=racePalette[j+1]
    const name=part(row,'b','●  '+label);name.style.color=c;name.title=label
    part(row,'strong',fmt(common.rmse,4)+' '+unit)
    const bar=part(part(card,'i',''),'span')
    bar.style.width=100*common.rmse/scale+'%';bar.style.background=c
    part(card,'small','覆盖 '+(coverage==null?'—':fmt(coverage*100,1)+'%')+'　自身 '+fmt(available.rmse,4)+'　P95 共同 '+fmt(common.p95,4))
  }
  const best=ranked[0],last=ranked.at(-1)
  let msg='没有共同有效样本，请检查时间范围或姿态数据。'
  if(count){
    const gap=last.common.rmse-best.common.rmse
    msg=gap<1e-8?'各算法在共同样本上的 RMSE 基本相同。':best.label+' 的共同 RMSE 最低，比 '+last.label+' 低 '+fmt(gap,4)+' '+unit+'。'
    if(count<total)msg+=' 共同评分排除了 '+(total-count)+' 个样本，请同时检查覆盖率。'
  }
  set('raceInsight',msg)
  set('raceMeasure',raceNames[raceMetric.value]+'  /  '+unit)
  raceStatistics()
  paintRace()
}
function raceCamera(mode='reset'){
  const kitti=race.source==='kitti'||(race.source==='local'&&raceLocal.format==='kitti')
  const flat=mode==='flat'||(mode==='reset'&&kitti)
  race.yaw=flat?0:-.45;race.pitch=flat?(kitti?0:Math.PI/2):.68;race.zoom=1
  race.bounds=slamBounds(race.tracks[0],race.tracks.slice(1).flat())
}
for(const [id,mode] of [['race3d','3d'],['raceFlat','flat'],['raceReset','reset']])el(id).onclick=()=>{raceCamera(mode);paintRace()}
function raceLayer(id,render){
  const [g,w,h]=canvas(id)
  const layer=document.createElement('canvas')
  layer.width=w*2;layer.height=h*2
  const ctx=layer.getContext('2d')
  ctx.scale(2,2);ctx.font='12px Consolas,monospace'
  render(ctx,w,h)
  return ()=>{g.clearRect(0,0,w,h);g.drawImage(layer,0,0,w,h);return [g,w,h]}
}
function paintRace(){
  if(workspace!=='race'||!race?.m)return
  const {tracks,yaw,pitch,zoom,bounds:{mid,size},m,max,times}=race
  race.map=raceLayer('raceMap',(g,w,h)=>{
    const k=.45*Math.min(w,h)*zoom/size
    const project=p=>{
      if(!p)return null
      const x=p[0]-mid[0],y=p[1]-mid[1],z=p[2]-mid[2]
      return [w/2+k*(x*Math.cos(yaw)-y*Math.sin(yaw)),h/2-k*((x*Math.sin(yaw)+y*Math.cos(yaw))*Math.sin(pitch)+z*Math.cos(pitch))]
    }
    const step=10**Math.floor(Math.log10(110/k))
    for(let x=w/2%(step*k);x<w;x+=step*k)line(g,[[x,0],[x,h]],'#1b344690',1)
    for(let y=h/2%(step*k);y<h;y+=step*k)line(g,[[0,y],[w,y]],'#1b344690',1)
    race.points=tracks.map(t=>t.map(project))
    g.lineJoin='round'
    for(let j=tracks.length-1;j>=0;j--){
      if(!race.visible[j])continue
      const c=racePalette[j]
      line(g,race.points[j],c+'25',6)
      line(g,race.points[j],c,j?2.1:1.6,j?[]:[5,5])
    }
    g.fillStyle='#b2c9e0';g.fillText('拖动旋转  /  滚轮缩放  /  点击定位',16,19)
    line(g,[[16,h-17],[16,h-12],[16+step*k,h-12],[16+step*k,h-17]],'#b2c9e0',1.3)
    g.fillText(step+' m',16,h-23)
    for(const [j,axis] of ['X','Y','Z'].entries()){
      const p=mid.slice();p[j]+=25/k
      const [x,y]=project(p),a=w-46,b=h-43
      if(Math.hypot(x-w/2,y-h/2)<4)continue
      const tip=[a+x-w/2,b+y-h/2],color=['#fe869d',mint,'#85bfff'][j]
      line(g,[[a,b],tip],color,1.6);g.fillStyle=color;g.fillText(axis,tip[0]+3,tip[1])
    }
  })
  race.curve=raceLayer('raceSeries',(g,w,h)=>{
    const top=max>1e-9?max*1.06:1
    race.cx=i=>56+(w-74)*times[i]/(times.at(-1)||1)
    race.cy=y=>10+(h-38)*(1-y/top)
    for(let i=0;i<4;i++){
      const value=i*top/3,y=race.cy(value)
      line(g,[[56,y],[w-18,y]],'#284056',1)
      g.fillStyle='#99b2ca';g.fillText(value.toPrecision(3),1,y+4)
    }
    const ticks=w<500?3:6
    for(let i=0;i<=ticks;i++){
      g.fillText(fmt(times.at(-1)*i/ticks,1)+'s',40+(w-93)*i/ticks,h-5)
    }
    for(const [j,s] of m.runs.entries()){
      const pts=s.values.map((v,i)=>v==null?null:[race.cx(i),race.cy(v)])
      line(g,pts,racePalette[j+1],1.8)
      for(let i=0;i<pts.length;i++)if(pts[i]&&!pts[i-1]&&!pts[i+1])dot(g,...pts[i],2,racePalette[j+1])
    }
  })
  const current=el('raceCurrent');current.replaceChildren()
  race.readouts=m.runs.map((s,j)=>{
    const node=part(current,'span','');node.style.color=racePalette[j+1];return node
  })
  distributionPlots()
  raceDraw()
}
function raceDraw(){
  const {i,m,visible,points,times}=race
  const [g]=race.map(),[ctx,,h]=race.curve()
  line(ctx,[[race.cx(i),6],[race.cx(i),h-26]],'#fff9',1,[3,3])
  for(const [j,pts] of points.entries()){
    if(!visible[j]||!pts[i])continue
    const c=racePalette[j]
    line(g,pts.slice(Math.max(0,i-16),i+1),c,3.4)
    dot(g,...pts[i],12,c+'33');dot(g,...pts[i],7-j*.8,c);dot(g,...pts[i],2.5,'#071321')
  }
  // Magnify the current residuals about the reference without distorting the main view.
  if(g.canvas.clientWidth>530){
    const [x,y]=points[0][i],cx=g.canvas.clientWidth-93,cy=103
    const span=Math.max(1,...points.map(t=>t[i]?Math.hypot(t[i][0]-x,t[i][1]-y):0))
    const gain=Math.min(40,52/span)
    g.save()
    g.lineWidth=1.3;g.beginPath();g.arc(cx,cy,72,0,Math.PI*2)
    g.fillStyle='#081627f7';g.fill();g.strokeStyle='#44637b';g.stroke();g.clip()
    for(const r of [24,48]){g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.strokeStyle='#253d56';g.stroke()}
    line(g,[[cx-72,cy],[cx+72,cy]],'#2d4c63',1)
    line(g,[[cx,cy-72],[cx,cy+72]],'#2d4c63',1)
    for(let j=0;j<points.length;j++){
      const p=points[j][i]
      if(!p||!visible[j])continue
      const tip=[cx+(p[0]-x)*gain,cy+(p[1]-y)*gain]
      line(g,[[cx,cy],tip],racePalette[j],1.4)
      dot(g,...tip,5,racePalette[j])
    }
    g.restore()
    g.textAlign='center';g.fillStyle='#bad7ef'
    g.fillText('当前偏差 · '+fmt(gain,1)+'×',cx,cy+90)
  }
  for(const [j,s] of m.runs.entries()){
    const value=s.values[i]
    if(value!=null)dot(ctx,race.cx(i),race.cy(value),4,racePalette[j+1])
    race.readouts[j].textContent=s.label+' '+fmt(value,3)
  }
  el('raceSeek').value=i
  race.sectionUpdate()
  set('raceTime',fmt(times[i],2)+' s · '+(i+1)+' / '+race.n)
}
function raceJump(i){raceStop();race.i=i;raceDraw()}
el('raceSeek').oninput=e=>raceJump(Number(e.target.value))
el('racePeak').onclick=()=>raceJump(race.peak)
el('raceSeries').onclick=e=>{
  let best=0
  for(let i=1;i<race.n;i++)if(Math.abs(e.offsetX-race.cx(i))<Math.abs(e.offsetX-race.cx(best)))best=i
  raceJump(best)
}
const raceMap=el('raceMap')
raceMap.onpointerdown=e=>{
  raceMap.setPointerCapture(e.pointerId)
  race.drag=[e.clientX,e.clientY,race.yaw,race.pitch]
}
raceMap.onpointermove=e=>{
  if(!race?.drag)return
  const [x,y,a,b]=race.drag
  race.yaw=a+.008*(e.clientX-x);race.pitch=Math.max(-1.571,Math.min(1.571,b+.008*(e.clientY-y)))
  paintRace()
}
raceMap.onpointerup=e=>{
  const d=race?.drag
  if(!d)return
  race.drag=null
  if(Math.hypot(e.clientX-d[0],e.clientY-d[1])>5)return
  let best=24,index=-1
  race.points.forEach((pts,j)=>{
    if(race.visible[j])pts.forEach((p,i)=>{
      if(!p)return
      const dist=Math.hypot(p[0]-e.offsetX,p[1]-e.offsetY)
      if(dist<best){best=dist;index=i}
    })
  })
  if(index>=0)raceJump(index)
}
raceMap.onlostpointercapture=()=>{if(race)race.drag=null}
raceMap.onwheel=e=>{e.preventDefault();race.zoom=Math.max(.3,Math.min(12,race.zoom*Math.exp(-e.deltaY*.001)));paintRace()}
el('racePlay').onclick=()=>{
  if(raceAnimation)return raceStop()
  if(race.i===race.n-1)raceJump(0)
  let t=race.times[race.i],prev=performance.now()
  set('racePlay','暂停')
  function tick(now){
    t+=(now-prev)*parseFloat(el('raceRate').value)/1000;prev=now
    const old=race.i
    while(race.i+1<race.n&&race.times[race.i+1]<=t)race.i++
    if(old!==race.i)raceDraw()
    if(race.i===race.n-1)raceStop()
    else raceAnimation=requestAnimationFrame(tick)
  }
  raceAnimation=requestAnimationFrame(tick)
}
new ResizeObserver(paintRace).observe(raceMap)
