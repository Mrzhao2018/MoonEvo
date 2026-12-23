let appliedThreshold=.1,incidents=[]
const scope=el('eventFilter'),cutoff=el('eventLimit')
const endNames={recovered:'回到阈值内',observed:'恢复观测',gap:'时间轴中断',open:'至记录末尾',unavailable:'后续缺测'}
function clearEvents(){
  incidents=[]
  scope.replaceChildren()
  el('motionData').replaceChildren()
  el('eventList').replaceChildren()
}
el('recheck').onclick=()=>{
  if(!cutoff.reportValidity())return
  appliedThreshold=cutoff.valueAsNumber
  run(demoName)
}
function setupEvents(){
  cutoff.value=appliedThreshold
  const body=el('motionData')
  for(const id of data.ids){
    const c=data.summary.control[id],row=body.insertRow()
    part(row.insertCell(),'button',id).onclick=()=>jumpEvent({id},frame)
    for(const [key,n] of [['velocity_rmse_m_s','velocity_samples'],['acceleration_rmse_m_s2','acceleration_samples']]){
      row.insertCell().textContent=fmt(c[key],4)+' ('+c[n]+')'
    }
    const lag=row.insertCell(),response=row.insertCell()
    for(const [axis,{lag:l,step:s}] of Object.entries(c.axes)){
      if(l)part(lag,'button',axis.toUpperCase()+' '+fmt(l.seconds)+' ('+fmt(seconds[l.from],2)+'–'+fmt(seconds[l.to],2)+' s)').onclick=()=>jumpEvent({id},l.from)
      if(s)part(response,'button',axis.toUpperCase()+' '+fmt(s.overshoot_pct,1)+'% / '+(s.settling_s==null?'—':fmt(s.settling_s)+' s')).onclick=()=>jumpEvent({id},s.start)
    }
    for(const cell of [lag,response])if(!cell.childElementCount)cell.textContent='—'
  }
  scope.add(new Option('全部成员',''))
  for(const id of data.ids)scope.add(new Option(id,id))
  listEvents()
}
function jumpEvent(e,i){
  stop();selected=e.id;frame=i
  if(panel==='matrix')changePanel(formationReady()?'formation':'path','raw:'+e.id)
  else{
    if(panel==='path'&&robot.value){robot.value=e.id;resetView()}
    focusRobot(e.id)
  }
  el('dashboard').scrollIntoView({block:'nearest'})
}
function listEvents(){
  const root=el('eventList')
  root.replaceChildren()
  incidents=data.summary.events.filter(e=>!scope.value||e.id===scope.value).sort((a,b)=>a.first-b.first)
  set('eventTitle','异常时间轴 · '+incidents.length+' 段')
  const note=data.summary.warnings.includes('raw_components_in_different_frames')?'坐标系不同，请先核对原始误差。':''
  set('eventNote',note+'粉色为原始位置误差超过 '+data.summary.threshold_m+' m，紫色为缺测或时间跨度超限。点击色带查看最近峰值。')
  let n=0
  function more(){
    const end=Math.min(n+40,incidents.length)
    for(;n<end;n++){
      const e=incidents[n],lost=e.kind==='missing'
      const row=part(root,'div','');row.className='row between wrap'
      const title=part(row,'b',e.id+' · '+(lost?'数据不可用':'跟踪超限'))
      title.style.color=lost?lilac:coral
      const controls=part(row,'div','');controls.className='row wrap'
      const jump=(text,i)=>{part(controls,'button',text+' '+fmt(seconds[i])+' s').onclick=()=>jumpEvent(e,i)}
      jump('开始',e.first)
      if(!lost)jump('峰值 '+fmt(e.peak_m*100,1)+' cm ·',e.peak)
      if(e.return_ns!=null)jump(endNames[e.end],e.last+1)
      else part(controls,'span',endNames[e.end])
      part(row,'span',(e.return_ns==null?'已观测跨度 ':'持续 ')+fmt(e.duration_s)+' s')
    }
    if(n<incidents.length){
      const next=part(root,'button','加载更多')
      next.onclick=()=>{next.remove();more()}
    }
  }
  more();eventBand()
}
scope.onchange=listEvents
function eventBand(){
  if(!data||!el('eventBand').clientWidth)return
  const [g,w,h]=canvas('eventBand'),x=i=>seconds[i]*w/(seconds.at(-1)||1)
  for(const e of incidents){
    g.fillStyle=e.kind==='missing'?lilac:coral
    g.fillRect(Math.min(w-2,x(e.first)),e.kind==='missing'?h/2:0,Math.max(2,x(e.last+(e.return_ns==null?0:1))-x(e.first)),h/2)
  }
}
new ResizeObserver(eventBand).observe(el('eventBand'))
el('eventBand').onclick=e=>{
  const t=e.offsetX/e.target.clientWidth*seconds.at(-1)
  if(!incidents.length)return
  const score=a=>Math.abs(seconds[a.peak]-t)
  const nearest=incidents.reduce((a,b)=>score(a)<=score(b)?a:b)
  jumpEvent(nearest,nearest.peak)
}
