// Selections and annotations keep the full experiment and playhead intact.
// Every report uses the active input snapshot.
const sliceDialog=el('sliceDialog'),sliceJob=inspectorJob(sliceDialog)
let sliceRange=null,sliceDrag=null,sliceReport=null
function sliceStamp({lo,hi}){
  return fmt(seconds[lo],3)+' – '+fmt(seconds[hi],3)+' s · '+(hi-lo+1)+' 帧'
}
function markSlice(range){
  sliceRange=range
  set('sliceRange',range?sliceStamp(range):'单击定位 · 横向拖选片段')
  el('sliceClear').hidden=!range
  if(data&&el('curve').clientWidth)plotCurve('curve',range,frame)
}
function resetSlice(){
  resetMarks()
  sliceJob.cancel()
  sliceDrag=null;sliceReport=null
  if(sliceDialog.open)sliceDialog.close()
  markSlice(null)
}
el('sliceClear').onclick=()=>markSlice(null)
el('sliceOpen').onclick=()=>openSlice(sliceRange||{lo:0,hi:seconds.length-1})
sliceDialog.onclose=()=>{
  if(sliceDialog.open)return
  sliceJob.cancel();sliceDrag=null;sliceReport=null
}
function bindSliceChart(name){
  const node=el(name),main=name==='curve'
  const paint=range=>plotCurve(name,range,main?frame:null)
  function selection(e){
    const i=curveIndex(e),j=sliceDrag.start
    return {lo:Math.min(i,j),hi:Math.max(i,j)}
  }
  node.onpointerdown=e=>{
    if(!data||!e.isPrimary||e.button!==0||sliceDrag)return
    stop();tip.hidden=true
    node.setPointerCapture(e.pointerId)
    sliceDrag={node,id:e.pointerId,start:curveIndex(e),x:e.clientX}
  }
  node.onpointermove=e=>{
    if(!sliceDrag){if(main)curveHover(e);return}
    if(sliceDrag.node!==node||sliceDrag.id!==e.pointerId||cutoff.disabled)return
    if(Math.abs(e.clientX-sliceDrag.x)<4&&!sliceDrag.moved)return
    sliceDrag.moved=true
    const range=selection(e)
    paint(range)
    set(main?'sliceRange':'sliceSpan',sliceStamp(range))
  }
  node.onpointerup=e=>{
    if(sliceDrag?.node!==node||sliceDrag.id!==e.pointerId)return
    const range=selection(e),moved=sliceDrag.moved||Math.abs(e.clientX-sliceDrag.x)>=4
    sliceDrag=null
    if(moved&&!cutoff.disabled){
      if(main)openSlice(range)
      else runSlice(range)
    }else if(main)seek(curveIndex(e))
  }
  node.onpointerleave=()=>{tip.hidden=true}
  node.onpointercancel=node.onlostpointercapture=e=>{
    if(sliceDrag?.node!==node||sliceDrag.id!==e.pointerId)return
    sliceDrag=null
    if(main)markSlice(sliceRange)
    else previewSlice()
  }
}
bindSliceChart('curve')
bindSliceChart('sliceChart')

function openSlice(range){
  if(!singleInput||cutoff.disabled)return
  stop();tip.hidden=true
  const names=singleInput.names
  set('sliceExperiment',names.reference?names.reference+' → '+names.estimate:demos[demoName])
  set('sliceSeries','全程曲线 · '+(panel==='matrix'?pairType.selectedOptions[0].text+' · '+pairKey.replace('|',' → '):metric.selectedOptions[0]?.text))
  for(const id of ['sliceFirst','sliceLast'])el(id).max=seconds.length
  // An event button and a matrix selection both refer to the original axis.
  el('sliceMetric').replaceChildren()
  sliceDialog.showModal();sliceDialog.scrollTop=0
  runSlice(range)
}
function readSlice(){
  const a=el('sliceFirst'),b=el('sliceLast')
  if(!a.validity.valid||!b.validity.valid||a.valueAsNumber>b.valueAsNumber)return null
  return {lo:a.valueAsNumber-1,hi:b.valueAsNumber-1}
}
function previewSlice(){
  if(!sliceDialog.open)return
  const range=readSlice()
  set('sliceSpan',range?sliceStamp(range):'请检查帧号')
  plotCurve('sliceChart',range,null)
}
new ResizeObserver(previewSlice).observe(el('sliceChart'))
function clearSliceResult(){
  sliceJob.cancel();sliceReport=null
  el('sliceMark').disabled=el('slicePlay').disabled=el('sliceSave').disabled=true
  el('sliceResult').hidden=true
}
for(const id of ['sliceFirst','sliceLast']){
  el(id).oninput=()=>{
    clearSliceResult()
    previewSlice()
    const ok=!!readSlice()
    el('sliceGo').disabled=!ok
    set('sliceStatus',ok?'按 Enter 或点击「重算片段」更新结果。':'请输入 1 到 '+seconds.length+' 之间的整数帧号，结束帧不能早于起始帧。')
  }
  el(id).onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();el('sliceGo').click()}}
}
el('sliceGo').onclick=()=>runSlice(readSlice())
el('sliceAll').onclick=()=>runSlice({lo:0,hi:seconds.length-1})
el('slicePlay').onclick=()=>{
  if(!sliceReport)return
  const {lo,hi}=sliceRange
  sliceDialog.close()
  seek(lo)
  el('dashboard').scrollIntoView({block:'nearest'})
  if(hi>lo)playUntil(hi)
}
el('sliceSave').onclick=()=>{
  if(!sliceReport)return
  const report={...sliceReport,annotation:activeMark()}
  download('segment-'+(sliceRange.lo+1)+'-'+(sliceRange.hi+1)+'.json',JSON.stringify(report,null,2))
}
function runSlice(range){
  if(!range||!singleInput)return
  clearSliceResult()
  const {lo,hi}=range,source=singleInput
  el('sliceFirst').value=lo+1;el('sliceLast').value=hi+1
  previewSlice()
  el('sliceGo').disabled=true
  set('sliceStatus','正在计算所选 '+(hi-lo+1)+' 帧…')
  function fail(message){
    el('sliceGo').disabled=false
    set('sliceStatus','片段计算失败 · '+message)
  }
  const request={...source.request,inspect:'segment',first_ns:data.time[lo],last_ns:data.time[hi]}
  sliceJob.run(request,({segment})=>{
    if(source!==singleInput)return fail('实验参数已改变，请重算。')
    if(segment.frames!==hi-lo+1||segment.evaluation_start_ns!==request.first_ns||segment.evaluation_last_ns!==request.last_ns)
      return fail('时间轴与当前实验不一致。')
    sliceReport=segment
    markSlice(range)
    updateSliceMark()
    set('sliceStatus','')
    el('sliceResult').hidden=false
    set('slicePlay',hi===lo?'定位此帧':'▶ 回放片段')
    el('slicePlay').disabled=el('sliceSave').disabled=false
    showSlice(segment)
  },fail)
}
function sliceValue(v,suffix=' m'){
  return v==null?'—':fmt(v,4)+suffix
}
function showSlice(s){
  const team=s.metrics['raw:team'],many=data.ids.length>1,base=data.summary
  const cards=el('sliceCards')
  cards.replaceChildren()
  function card(name,value,note){
    const box=part(cards,'div','')
    part(box,'small',name);part(box,'b',value);part(box,'small',note)
  }
  card('原始位置 RMSE',sliceValue(team.rmse),'全程 '+sliceValue(base.metrics['raw:team'].rmse))
  card(many?'全队完整帧':'完整帧',s.complete+' / '+s.frames,'有效位置样本 '+team.valid+' / '+team.total)
  if(many){
    const p=s.stability
    card('机间距离 RMSE',sliceValue(p.pair_rmse_m),'有效机对样本 '+p.valid+' / '+p.total)
  }else{
    const rpe=s.metrics['rpe:'+data.ids[0]]
    card('相对位移 RPE',sliceValue(rpe.rmse),'有效步段 '+rpe.valid+' / '+rpe.total)
  }
  const gaps=s.events.filter(e=>e.kind==='missing').length
  card('成员异常',s.events.length+' 段','超限 '+(s.events.length-gaps)+' 段 · 缺测 '+gaps+' 段')
  el('sliceShape').hidden=!s.shapes.length
  if(s.shapes.length)showSliceShapes(s.shapes)
  const select=el('sliceMetric')
  const initial=select.value||(panel==='matrix'?
    {distance:'distance_abs',position:'relative_position_m',angle:'relative_rotation_deg'}[pairType.value]:
    metric.value.split(':')[0])
  select.replaceChildren()
  const modes=new Set(Object.keys(s.metrics).map(k=>k.split(':')[0]))
  for(const [type,label] of Object.entries(labels)){
    if(!modes.has(type)||!unit(type))continue
    select.add(new Option(label+' · '+unit(type),type))
  }
  if([...select.options].some(o=>o.value===initial))select.value=initial
  showSliceMetrics()
  showSliceEvents(s)
  const mismatch=s.warnings.includes('raw_components_in_different_frames')
  set('sliceNote',(mismatch?'两侧坐标系不同，原始位置误差需谨慎解释。 ':'')+
    '起止帧均计入，时间相对当前实验起点。沿用原时间配对和拟合窗口，RPE 仅计入两端都在片段内的步段。')
}
function showSliceShapes(shapes){
  const strip=el('sliceStrip')
  strip.replaceChildren()
  let lost=0,missing=0,previous
  for(const [i,{actual}] of shapes.entries()){
    const state=!actual?'missing':actual.rank<3?'loss':'solid'
    if(!actual)missing++
    else if(actual.rank<3)lost++
    if(state!==previous){
      const bar=part(strip,'i','')
      bar.className=state;bar.style.left=100*i/shapes.length+'%'
      previous=state
    }
  }
  const legend=el('sliceRanks')
  legend.replaceChildren()
  for(const [label,count,state] of [['三维',shapes.length-lost-missing,'solid'],['降维',lost,'loss'],['不可判定',missing,'missing']])
    part(legend,'span',label+' '+count+' 帧').className=state
}
el('sliceMetric').onchange=showSliceMetrics
function showSliceMetrics(){
  const s=sliceReport
  if(!s)return
  const type=el('sliceMetric').value,rows=el('sliceRows')
  const keys=Object.keys(s.metrics).filter(k=>k.startsWith(type+':')&&!k.endsWith(':team'))
  const pair=keys.some(k=>k.includes('|'))
  set('sliceObject',pair?'机对':'成员')
  rows.replaceChildren()
  keys.sort((a,b)=>(s.metrics[b].rmse??-1)-(s.metrics[a].rmse??-1))
  for(const key of keys){
    const row=rows.insertRow(),m=s.metrics[key],p=s.peaks[key]
    const name=key.slice(type.length+1).replace('|',' → ')
    row.insertCell().textContent=name
    row.insertCell().textContent=m.valid+' / '+m.total
    for(const v of [m.rmse,data.summary.metrics[key]?.rmse,m.p95])row.insertCell().textContent=fmt(v,4)
    const cell=row.insertCell()
    if(!p){cell.textContent='—';continue}
    const button=part(cell,'button',fmt(p.abs,4))
    button.title='返回全程并定位 '+p.first_ns+' ns'
    button.onclick=()=>{
      const i=data.time.indexOf(p.first_ns)
      if(i<0)return
      sliceDialog.close()
      if(data.series.has(key))changePanel(panel==='formation'?'formation':'path',key)
      seek(i)
      el('dashboard').scrollIntoView({block:'nearest'})
    }
  }
  el('sliceTable').scrollTop=0
  const note=type==='relative_position_m'?'相对位置按机对首个成员的机体系计算，缺少姿态时无值。':
    type.startsWith('rpe')?'按原步长 '+s.config.step+' 帧计算，缺测会中断步段。':'点击峰值可回到全程对应帧。'
  set('sliceTableNote',note+'　— 表示无有效样本。')
}
function showSliceEvents(s){
  const list=el('sliceEvents'),events=s.events.slice().sort((a,b)=>a.first-b.first)
  const lo=sliceRange.lo
  set('sliceThreshold','位置阈值 '+s.threshold_m+' m')
  list.replaceChildren();list.scrollTop=0
  if(!events.length)part(list,'small','片段内没有跟踪超限或缺测。')
  let index=0
  function more(){
    const end=Math.min(events.length,index+40)
    for(;index<end;index++){
      const e=events[index],missing=e.kind==='missing'
      const label=patterns[e.evidence.pattern]||patterns[e.kind]
      const row=part(list,'button','')
      if(missing)row.className='missing'
      const head=part(row,'div','')
      head.className='row between wrap'
      part(head,'b',e.id+' · '+label)
      part(head,'span',missing?'定位缺口 ↗':fmt(e.peak_m,3)+' m ↗')
      part(row,'small',(e.first===0?(missing?'起点已缺测 · ':'起点已超限 · '):'')+fmt(seconds[lo+e.first],3)+' – '+fmt(seconds[lo+e.last],3)+' s · '+
        (e.end==='open'?'延续至片段末':endNames[e.end]))
      row.onclick=()=>{
        sliceDialog.close()
        jumpEvent(e,lo+(missing?e.first:e.peak))
      }
    }
    if(index<events.length){
      const button=part(list,'button','加载更多')
      button.onclick=()=>{button.remove();more()}
    }
  }
  more()
}
