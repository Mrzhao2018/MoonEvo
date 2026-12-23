// The walkthrough borrows the comparison panel, never the user's pinned runs.
let tourState=null
function beginTour(){
  if(demoName!=='corridor'||!data)return
  stop()
  tourState={
    pinned,preset,panel,frame,selected,pairKey,vectorYaw,vectorPitch,yaw,pitch,zoom,
    tags:el('tags').value,rate:el('rate').value,pairType:pairType.value,robot:robot.value,
    metric:metric.value,group:group.value,weight:weight.value,family:family.value,
    draft:el('runName').value,step:0
  }
  cancelComparison()
  el('tags').value='focus'
  pinned=[];preset=true;weight.value='equal_series'
  document.body.classList.add('guided')
  el('guide').hidden=false
  set('tour','退出导览');el('tour').setAttribute('aria-pressed','true')
  goStep(1)
}
function endTour(redraw=true){
  stop();cancelComparison()
  const saved=tourState
  pinned=saved.pinned;preset=saved.preset
  el('rate').value=saved.rate
  el('tags').value=tourState.tags
  weight.value=tourState.weight
  family.value=tourState.family
  tourState=null
  document.body.classList.remove('guided')
  el('guide').hidden=true;el('recap').close()
  set('tour','▶ 演示导览');el('tour').setAttribute('aria-pressed','false')
  if(!redraw)return
  // Restore the paused workspace, including the direction of an inspected pair.
  ;({panel,frame,selected,pairKey,vectorYaw,vectorPitch}=saved)
  pairType.value=saved.pairType
  robot.value=saved.robot
  metric.value=saved.metric
  selectTab()
  if(panel==='compare'){
    showComparison()
    el('runName').value=saved.draft
  }else if(panel==='matrix'){
    selectPair()
  }else{
    resetView()
    ;({yaw,pitch,zoom}=saved)
    selectSeries()
  }
  if(group.value!==saved.group){group.value=saved.group;table()}
  el('tour').focus()
}
function updateGuidePrompt(){
  const {step,peak}=tourState
  const atPeak=frame===peak
  let message
  if(step===1){
    message=atPeak?'已定位 9 号机的峰值。蓝色是目标位置，粉色虚线标出横向偏差。哪些机对受到了影响？':
      frame<peak?'4 米宽的队形要穿过 2.4 米窄道。留意 9 号机，回放将在偏差峰值暂停。':
      '已过偏差峰值。观察 9 号机如何追上队形，或点击重播再次查看。'
  }else if(step===2){
    message=!atPeak?'当前帧已离开 9 号机的偏差峰值。点击「回到峰值」恢复相对位置矩阵。':
      pairType.value==='position'?'峰值时刻，9 号机所在行和列同时亮起。点击色块，对比不同机对的相对位置。':
      '当前显示机间距离的变化。点击「回到峰值」查看相对位置误差。'
    el('replay').hidden=atPeak&&pairType.value==='position'
  }else{
    message='用四架领机推算其余六架的位置。比较两组的全程残差，找出偏离队形的跟随机。'
  }
  if(el('prompt').textContent!==message)set('prompt',message)
}
function goStep(step){
  stop()
  if(tourState.step===3)cancelComparison()
  tourState.step=step
  for(const b of document.querySelectorAll('[data-step]')){
    b.setAttribute('aria-current',Number(b.dataset.step)===step?'step':'false')
  }
  el('advance').disabled=step===3
  el('replay').hidden=step!==1
  set('advance',['','查看机间矩阵 →','与同步组对比 →','查看结论 →'][step])
  set('replay',step===2?'↺ 回到峰值':'↺ 重播')
  window.scrollTo(0,0)
  el('curveTip').hidden=true
  if(step===1){
    frame=0;selected='9';changePanel('formation','holdout:9')
    tourState.peak=peak
    updateGuidePrompt()
    el('play').click()
  }else if(step===2){
    frame=tourState.peak
    pairType.value='position';pairKey='4|9'
    vectorYaw=-.42;vectorPitch=.72;changePanel('matrix')
  }else{
    updateGuidePrompt()
    changePanel('compare')
  }
}
function recap(){
  const row=comparison.rows.find(r=>r.metric==='holdout:9')
  const cm=x=>fmt(x*100,2)+' cm'
  const peak=data.summary.metrics['holdout:9'].maximum
  const t=fmt(seconds[tourState.peak],2)+' s'
  const affected=data.ids.filter(id=>id!=='9'&&pairValues(id,'9',tourState.peak).position>1e-6)
  const facts=[
    [cm(peak),'9 号机在 '+t+' 达到最大留出残差。合成实验中，它比计划晚 1.2 秒收拢。'],
    [affected.length+' 个机对','峰值时刻，与 9 号机相关的机对均出现相对位置偏差。矩阵中正反方向只计一次。'],
    [cm(row.runs[1].rmse),'9 号机全程留出 RMSE，同步组为 '+cm(row.runs[0].rmse)+'。两组共用 '+row.common+' 帧。']
  ]
  const box=el('findings')
  box.replaceChildren()
  for(const [value,text] of facts){
    const section=part(box,'section','')
    part(section,'strong',value);part(section,'span',text)
  }
  const holdouts=comparison.rows.filter(r=>r.metric.startsWith('holdout:'))
  const table=['| 跟随机 | 共同帧 | 同步收拢 | 9 号机延迟收拢 |','|---|---:|---:|---:|',
    ...holdouts.map(r=>'| '+r.metric.split(':')[1]+' | '+r.common+' | '+r.runs.map(v=>cm(v.rmse)).join(' | ')+' |')]
  const totals=comparison.aggregates.holdout
  el('brief').onclick=()=>download('MoonEvo-corridor.md',[
    '# 十机穿越窄道 · 合成对照','MoonEvo '+data.summary.version+' · 通道宽 2.40 m',
    ...facts.map(([v,text])=>'**'+v+'**　'+text),
    '四架领机确定仿射变换，其他六架独立留出评估。延迟为预设条件，仅模拟质点运动，不能据此判断实飞安全。',
    '## 各跟随机的全程留出 RMSE',table.join('\n'),
    '按序列等权汇总 '+totals[0].samples+' 个共同样本，同步组为 '+cm(totals[0].equal_series)+'，延迟组为 '+cm(totals[1].equal_series)+'。结果四舍五入到 0.01 cm。'
  ].join('\n\n'))
  el('recap').showModal()
}
el('tour').onclick=()=>tourState?endTour():beginTour()
el('finish').onclick=()=>endTour()
el('evidence').onclick=()=>el('saveCompare').click()
el('replay').onclick=()=>goStep(tourState.step)
el('advance').onclick=()=>tourState.step===3?recap():goStep(tourState.step+1)
for(const b of document.querySelectorAll('[data-step]'))b.onclick=()=>goStep(Number(b.dataset.step))
document.addEventListener('keydown',e=>{
  if(e.key==='Escape'&&tourState&&!document.querySelector('dialog[open]'))endTour()
})
