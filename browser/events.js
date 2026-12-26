let appliedThreshold=.1,incidents=[]
const scope=el('eventFilter'),cutoff=el('eventLimit')
const endNames={recovered:'回到阈值内',observed:'恢复观测',gap:'时间轴中断',open:'至记录末尾',unavailable:'后续缺测'}
function checkingThreshold(busy){
  cutoff.disabled=el('recheck').disabled=el('sliceOpen').disabled=el('markOpen').disabled=busy
  for(const b of el('eventList').querySelectorAll('.sliceIncident'))b.disabled=busy
  set('recheck',busy?'正在重算…':'重新分析')
}
function clearEvents(){
  checkingThreshold(false)
  set('eventError','')
  incidents=[]
  scope.replaceChildren()
  el('windowId').replaceChildren()
  el('motionData').replaceChildren()
  el('eventList').replaceChildren()
}
el('recheck').onclick=()=>{
  if(!singleInput||!cutoff.reportValidity()||cutoff.disabled)return
  // The import form can already contain the next experiment. Only change
  // the threshold of the request that produced the visible result.
  const request={...singleInput.request,threshold_m:String(cutoff.valueAsNumber)}
  set('eventError','')
  stop();checkingThreshold(true)
  function fail(message){
    checkingThreshold(false)
    cutoff.value=appliedThreshold
    set('eventError','阈值重算失败 · '+message)
  }
  try{
    computeRun(request,report=>{
      // Geometry, sample series and camera state are independent of the threshold.
      const {summary,documents,overview:svg}=report
      Object.assign(data,{summary,documents,overview:svg})
      singleInput={...singleInput,request}
      appliedThreshold=summary.threshold_m
      checkingThreshold(false)
      listEvents()
      if(workspace==='overview')overview()
      if(workspace==='paper'&&el('paperSource').value==='single')reportView()
    },fail)
  }catch(e){fail(e.message)}
}
function setupEvents(){
  cutoff.value=appliedThreshold
  for(const id of data.ids)el('windowId').add(new Option(id,id))
  el('windowId').value=selected
  el('motion').open=demoName==='timing'
  samplingPanel()
  const body=el('motionData')
  for(const id of data.ids){
    const c=data.summary.control[id],row=body.insertRow()
    part(row.insertCell(),'button',id).onclick=()=>jumpEvent({id},frame)
    for(const [key,n] of [['velocity_rmse_m_s','velocity_samples'],['acceleration_rmse_m_s2','acceleration_samples']]){
      row.insertCell().textContent=fmt(c[key],4)+' ('+c[n]+')'
    }
    const lag=row.insertCell(),response=row.insertCell()
    for(const [axis,{lag:l,step:s}] of Object.entries(c.axes)){
      if(l){
        const b=part(lag,'button',axis.toUpperCase()+' '+fmt(l.seconds)+' ('+fmt(seconds[l.from],2)+'–'+fmt(seconds[l.to],2)+' s) · '+l.support+' 个间隔'+(l.long_shift?' · 时移超过运动段，需复核':''))
        if(l.long_shift)b.style.color=gold
        b.onclick=()=>jumpEvent({id},l.from)
      }
      if(s)part(response,'button',axis.toUpperCase()+' '+fmt(s.overshoot_pct,1)+'% / '+(s.settling_s==null?'—':fmt(s.settling_s)+' s')).onclick=()=>jumpEvent({id},s.start)
    }
    for(const [i,name] of ['成员','速度 RMSE · m/s','加速度 RMSE · m/s²','时移 · s（参考时段）','超调 / 稳定时间'].entries())row.cells[i].dataset.name=name
    for(const cell of [lag,response])if(!cell.childElementCount)cell.textContent='—'
  }
  scope.add(new Option('全部成员',''))
  for(const id of data.ids)scope.add(new Option(id,id))
  listEvents()
}
function jumpEvent(e,i){
  stop();selected=e.id;frame=i
  el('windowId').value=e.id;samplingPanel()
  if(panel==='matrix')changePanel(formationReady()?'formation':'path','raw:'+e.id)
  else{
    if(panel==='path'&&robot.value){robot.value=e.id;resetView()}
    focusRobot(e.id)
  }
  el('dashboard').scrollIntoView({block:'nearest'})
}
const patterns={frame_mismatch:'坐标系不同',incomplete:'全队同步样本不足',tracking:'跟踪超限',rank_loss:'队形降维',leader:'单架领机超限',isolated:'单机超限',common_shift:'全队共同偏移',relative_change:'多机相对位置变化',leader_missing:'领机数据不可用',missing:'数据不可用'}
function listEvents(){
  const root=el('eventList')
  root.replaceChildren()
  incidents=data.summary.events.filter(e=>!scope.value||e.id===scope.value).sort((a,b)=>a.first-b.first)
  set('eventTitle','异常时间轴 · '+incidents.length+' 段')
  const note=data.summary.warnings.includes('raw_components_in_different_frames')?'坐标系不同，请先核对原始误差。':''
  const stability=data.summary.stability
  const pairs=stability.total?'机间距离 RMSE '+fmt(stability.pair_rmse_m,4)+' m（有效 '+stability.valid+'/'+stability.total+'）。':''
  set('eventNote',note+pairs+'粉色为原始位置误差超过 '+data.summary.threshold_m+' m，紫色为缺测或时间跨度超限。点击色带查看最近峰值。')
  let n=0
  function more(){
    const end=Math.min(n+40,incidents.length)
    for(;n<end;n++){
      const e=incidents[n],lost=e.kind==='missing'
      const row=part(root,'div','');row.className='row between wrap'
      const title=part(row,'b',e.id+' · '+patterns[e.evidence.pattern])
      title.style.color=lost?lilac:coral
      const controls=part(row,'div','');controls.className='row wrap'
      const jump=(text,i)=>{part(controls,'button',text+' '+fmt(seconds[i])+' s').onclick=()=>jumpEvent(e,i)}
      const inspect=part(controls,'button','分析此段')
      inspect.className='sliceIncident'
      inspect.disabled=cutoff.disabled
      inspect.onclick=()=>openSlice({lo:e.first,hi:e.last})
      jump('开始',e.first)
      if(!lost)jump('峰值 '+fmt(e.peak_m*100,1)+' cm ·',e.peak)
      if(e.return_ns!=null)jump(endNames[e.end],e.last+1)
      else part(controls,'span',endNames[e.end])
      const evidence=e.evidence
      const hints=Object.entries(e.timing_hint_s||{}).map(([axis,s])=>axis.toUpperCase()+' 轴'+(s>0?'滞后':'提前')+fmt(Math.abs(s))+' s，需核对时钟与响应')
      if(evidence.affected!=null&&data.ids.length>1)hints.unshift('峰值时 '+evidence.affected+'/'+data.ids.length+' 台超限 · 平均偏移向量长度 '+fmt(evidence.mean_offset_m)+' m · 去平移 RMSE '+fmt(evidence.centered_rmse_m)+' m')
      if(hints.length)part(row,'span',hints.join(' · ')).style.order='1'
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

function samplingPanel(){
  const id=el('windowId').value
  if(!data||!id)return
  const info=data.summary.control[id].sampling
  const modes={uniform:'等间隔',resampled:'连续段重采样',insufficient:'共同观测不足',frame_mismatch:'坐标系不同'}
  set('windowMode',modes[info.method])
  set('windowInfo','有效 '+info.paired+'/'+info.frames+' 帧 · '+info.segments+' 段 · 最大配对时差 '+fmt(Number(info.max_skew_ns)/1e6)+' ms')
  const used=info.grid_count>=2
  set('windowRange',used?fmt(seconds[info.first])+' – '+fmt(seconds[info.last])+' s · '+info.grid_count+' 点 · 周期 '+fmt(Number(info.period_ns)/1e6)+' ms':'无可用时移窗口')
  const plot=el('windowPlot')
  if(!plot.clientWidth)return
  const [g,w,h]=canvas('windowPlot'),rows=data.series.get('raw:'+id)
  const width=w/rows.length
  for(let i=0;i<rows.length;i++){
    g.fillStyle=rows[i]?.value==null?lilac:used&&i>=info.first&&i<=info.last?mint:sky
    g.fillRect(Math.floor(i*width),6,Math.max(1,Math.floor((i+1)*width)-Math.floor(i*width)),h-12)
  }
}
el('windowId').onchange=samplingPanel
new ResizeObserver(samplingPanel).observe(el('windowPlot'))
el('windowPlot').onclick=e=>{
  const i=Math.floor(e.offsetX/e.target.clientWidth*seconds.length)
  jumpEvent({id:el('windowId').value},Math.min(seconds.length-1,i))
}
