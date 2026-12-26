// Inspect the draft in its own worker. Neither the visible result nor a
// threshold recheck should be replaced by a diagnostic request.
const qualityDialog=el('quality')
let diagnostic=null
// Each inspector has its own cancellable job. Requests never supersede the
// active experiment, a threshold recheck, or another inspector's request.
function inspectorJob(dialog){
  let current
  function cancel(){current?.terminate();current=null}
  function run(request,done,fail){
    cancel()
    try{
      const w=current=new Worker(workerUrl)
      function finish(answer){
        if(w!==current||!dialog.open)return
        cancel()
        if(answer.error)fail(answer.error)
        else done(answer)
      }
      w.onerror=e=>finish({error:e.message||'诊断线程异常'})
      w.onmessage=e=>finish(e.data)
      w.postMessage(request)
    }catch(e){cancel();fail(e.message)}
  }
  return {run,cancel}
}
const {run:diagnosticJob,cancel:stopDiagnosticJob}=inspectorJob(qualityDialog)
qualityDialog.onclose=()=>{
  // A queued close event can run after the dialog has already reopened.
  if(qualityDialog.open)return
  stopDiagnosticJob();diagnostic=null
}
function openQuality(draft){
  stop();raceStop();stopDiagnosticJob()
  const ctx=diagnostic={draft}
  el('qualityBody').hidden=true;el('saveQuality').disabled=true
  set('qualityStage',draft?'INPUT   /   导入预检':'ANALYSIS   /   当前实验')
  el('qualityStatus').classList.remove('error')
  set('qualityStatus','正在检查时间轴…')
  qualityDialog.showModal();qualityDialog.scrollTop=0
  return ctx
}
el('qualityDraft').onclick=async()=>{
  if(!checkIntake(false))return
  const ctx=openQuality(true)
  const request={},names={}
  function fail(message){
    if(ctx!==diagnostic)return
    el('qualityStatus').classList.add('error')
    set('qualityStatus',intakeMessage(message))
  }
  try{
    await readLocalInput(request,names)
    if(ctx!==diagnostic||!qualityDialog.open)return
    diagnosticJob({...request,inspect:'quality'},result=>showQuality(result,request,names),fail)
  }catch(e){fail(e.message)}
}
el('qualityOpen').onclick=()=>{
  if(!data||!singleInput)return
  openQuality(false)
  showQuality(data.summary,singleInput.request,singleInput.names)
}
const qPercent=x=>x==null?'—':x>0&&x<.001?'<0.1%':x<1&&x>.999?'>99.9%':(100*x).toFixed(1)+'%'
const qNumber=x=>x==null?'—':Number(x.toPrecision(5)).toString()
const qMillis=t=>t==null?'—':qNumber(Number(t)/1e6)
function showQuality(summary,request,names){
  const {quality,config}=summary
  const ids=Object.keys(quality.robots).sort((a,b)=>a.localeCompare(b,'en',{numeric:true}))
  Object.assign(diagnostic,{summary,quality,config,request})
  qualityPage(false)
  const members=el('qMembers')
  members.replaceChildren()
  set('qualityStatus',names.reference?names.reference+' → '+names.estimate:datasets[demoName]||demos[demoName])
  set('qCount',ids.length+' 台')
  set('qClock',quality.nominal_time?'KITTI · 名义 10 Hz':'时间戳 · 纳秒')
  el('saveQuality').disabled=false;el('qualityBody').hidden=false
  let firstWarning
  for(const id of ids){
    const {reference:r,estimate:e,overlap_fraction:f}=quality.robots[id]
    const button=part(members,'button',id)
    const m=summary.metrics?.['raw:'+id]
    const flag=!r.count||!e.count||r.long_gaps||e.long_gaps||f===0||m?.valid<m?.total
    if(flag)firstWarning??=id
    const note=part(button,'span',!r.count||!e.count?'单侧':m?qPercent(m.valid/m.total):flag?'检查':'')
    if(flag)note.className='warn'
    button.dataset.member=id
    button.onclick=()=>inspectMember(id)
  }
  inspectMember(firstWarning??(!diagnostic.draft&&ids.includes(selected)?selected:ids[0]))
}
el('saveQuality').onclick=()=>{
  const {summary,quality,config}=diagnostic
  download('quality.json',JSON.stringify({config,quality,frames:summary.frames,sync:summary.sync},null,2))
}
function inspectMember(id){
  const {quality,summary,config,draft}=diagnostic
  if(diagnostic.id===id)return
  diagnostic.id=id
  prepareOffsets()
  for(const button of el('qMembers').children)button.setAttribute('aria-pressed',button.dataset.member===id)
  set('qName','成员 '+id)
  const {reference:r,estimate:e,overlap_fraction:f,overlap_ns:duration}=quality.robots[id]
  const tips=[]
  if(!r.count||!e.count)tips.push('缺少'+(!r.count?'参考':'估计')+'轨迹，请核对两侧成员编号。')
  if(duration!=null){
    if(BigInt(r.last_ns)<BigInt(e.first_ns)||BigInt(e.last_ns)<BigInt(r.first_ns))
      tips.push('时间范围没有交集，请核对时间单位、起点与时钟偏移。')
    else if(duration==='0')tips.push('仅在一个时刻相交，请检查时间范围。')
  }
  if(r.long_gaps||e.long_gaps)tips.push('检测到长间隔，请核对日志是否断流或采样频率发生变化。')
  if(quality.nominal_time)tips.push('KITTI 时间由帧号生成，无法反映实际采样抖动。')
  if(config.reference[0].frame!==config.estimate[0].frame)tips.push('两侧坐标系不同，请先核对原始位置误差。')
  set('qSummary',duration==null?'时间范围不可比':'时间范围重叠 '+qNumber(Number(duration)/1e9)+' s　·　占参考时长 '+qPercent(f))
  const extent=el('qExtent')
  extent.replaceChildren()
  // Subtract as integers before converting elapsed time to screen coordinates.
  const axes=[r,e].filter(s=>s.count)
  if(axes.length){
    const lo=axes.map(s=>BigInt(s.first_ns)).reduce((a,b)=>a<b?a:b)
    const hi=axes.map(s=>BigInt(s.last_ns)).reduce((a,b)=>a>b?a:b)
    const scale=100/(Number(hi-lo)||1)
    for(const [label,s] of [['参考',r],['估计',e]]){
      const bar=part(part(extent,'div',label),'div','')
      bar.parentElement.className='qRange'
      if(!s.count)continue
      const mark=part(bar,'i','')
      mark.style.marginLeft='min(calc(100% - 2px), '+Number(BigInt(s.first_ns)-lo)*scale+'%)'
      mark.style.width=hi===lo?'2px':Number(BigInt(s.last_ns)-BigInt(s.first_ns))*scale+'%'
    }
  }
  const table=el('qMetrics')
  table.replaceChildren()
  for(const [label,read] of [
    ['完整输入',s=>s===r?'参考':'估计'],['样本数',s=>s.count],
    ['起点 ns',s=>s.first_ns],['终点 ns',s=>s.last_ns],
    ['典型频率 Hz',s=>qNumber(s.frequency_hz)],['周期 ms',s=>qMillis(s.period_ns)],
    ['抖动 P95 ms',s=>qMillis(s.jitter_p95_ns)],['最大间隔 ms',s=>qMillis(s.max_gap_ns)],
    ['长间隔次数',s=>s.long_gaps]
  ]){
    part(table,'span',label)
    for(const s of [r,e])part(table,'span',read(s)??'—').className=label.endsWith(' ns')?'timestamp':''
  }
  el('qPaired').hidden=draft
  if(!draft){
    const m=summary.metrics['raw:'+id]
    const gaps=summary.events.filter(t=>t.kind==='missing'&&t.id===id)
    const strip=el('qStrip')
    strip.replaceChildren()
    for(const gap of gaps){
      const segment=part(strip,'i','')
      segment.style.left='min(calc(100% - 2px), '+100*gap.first/m.total+'%)'
      segment.style.width=100*(gap.last-gap.first+1)/m.total+'%'
    }
    const sync=summary.sync['est:'+id],refSync=summary.sync['reference:'+id]
    set('qRate','评估窗口 · 有效 '+m.valid+' / '+m.total+' 帧　'+qPercent(m.valid/m.total))
    set('qPairNote','按评估帧排列，紫色为不可用 · '+gaps.length+' 段缺口'+
      (sync.method==='evo_nearest'?' · evo 近邻仅保留配对帧，查询匹配率 '+qPercent(sync.match_rate)+
        '，参考复用 '+refSync.reused+' 次，估计复用 '+sync.reused+' 次':'')+
      (m.valid?' · 有效帧最大配对时差 '+qMillis(summary.control[id].sampling.max_skew_ns)+' ms':''))
    el('qJump').hidden=!gaps.length
    el('qJump').onclick=()=>{
      const next=gaps.find(g=>g.first>frame)||gaps[0]
      qualityDialog.close()
      changePanel('path','raw:'+id)
      jumpEvent(next,next.first)
    }
  }
  set('qHints',tips.join(' '))
}
