// A comparison belongs to one evaluated experiment, never to its editable form.
// Carry checklist choices by exact timestamp pairs when names or notes change.
const spanDialog=el('spanDialog'),spanJob=inspectorJob(spanDialog)
const spanChoices=new Map()
let spanReports=null
const boundsKey=m=>m.segment_ns.join(':')
function resetSpanComparison(){
  spanChoices.clear()
  spanJob.cancel();spanReports=null
  if(spanDialog.open)spanDialog.close()
}
function syncMarkChoices(){
  const current=new Set(annotations.map(boundsKey))
  for(const key of spanChoices.keys())if(!current.has(key))spanChoices.delete(key)
  let count=[...spanChoices.values()].filter(Boolean).length
  for(const key of current)if(!spanChoices.has(key))spanChoices.set(key,count++<6)
}
function addMarkChoice(row,item){
  const box=part(row,'input','')
  box.type='checkbox';box.className='markPick'
  box.setAttribute('aria-label','对比 '+item.name)
  box.checked=spanChoices.get(boundsKey(item))
  box.onchange=()=>{
    spanChoices.set(boundsKey(item),box.checked)
    updateMarkChoices()
  }
}
function updateMarkChoices(){
  const boxes=[...el('markList').querySelectorAll('.markPick')]
  const n=boxes.filter(b=>b.checked).length
  for(const box of boxes)box.disabled=n>=6&&!box.checked
  el('markCompare').disabled=n<2||n>6
  set('markToggle',n?'清空勾选':'勾选前 '+Math.min(6,boxes.length)+' 段')
  set('choiceHint','已选 '+n+' 段 · 每次对比 2–6 段')
}
el('markToggle').onclick=()=>{
  const select=![...spanChoices.values()].some(Boolean)
  for(const [i,item] of annotations.entries())spanChoices.set(boundsKey(item),select&&i<6)
  showMarkList()
}
spanDialog.onclose=()=>{
  if(spanDialog.open)return
  spanJob.cancel();spanReports=null
}
el('markCompare').onclick=()=>{
  const source=singleInput,items=exportMarks().filter(m=>spanChoices.get(boundsKey(m)))
  if(!source||items.length<2||items.length>6)return
  markVersion++
  spanReports=null
  el('spanCSV').disabled=el('spanJSON').disabled=el('spanResult').hidden=true
  set('spanSource',el('bookSource').textContent+'　/　'+items.length+' 个片段')
  set('spanStatus','正在用同一套评估参数重算…')
  spanDialog.showModal();spanDialog.scrollTop=0
  const request={...source.request,inspect:'segments',segments_ns:items.map(m=>m.segment_ns)}
  spanJob.run(request,({segments})=>{
    if(source!==singleInput||segments.length!==items.length||segments.some((s,i)=>
      boundsKey(s)!==boundsKey(items[i])||s.frames!==data.time.indexOf(s.segment_ns[1])-data.time.indexOf(s.segment_ns[0])+1)){
      set('spanStatus','结果时间轴已改变，请返回标注重新选择。')
      return
    }
    const targets=studioModel('spans',{catalog:Object.keys(segments[0].metrics),members:data.ids})
    spanReports={targets,segments:segments.map((s,i)=>({...s,annotation:items[i]}))}
    const type=el('spanType'),base=el('spanBase')
    type.replaceChildren();base.replaceChildren()
    for(const [key,label] of Object.entries(labels)){
      if(Object.hasOwn(targets,key)&&unit(key))type.add(new Option(label,key))
    }
    items.forEach((m,i)=>base.add(new Option(m.name,String(i))))
    el('spanStat').value='rmse'
    el('spanTarget').replaceChildren()
    set('spanStatus','')
    el('spanCSV').disabled=el('spanJSON').disabled=el('spanResult').hidden=false
    updateSpanTargets()
  },error=>set('spanStatus','对比失败 · '+error))
}
function updateSpanTargets(){
  const type=el('spanType').value,select=el('spanTarget'),last=select.value
  select.replaceChildren()
  const ids=Object.keys(spanReports.targets[type])
  if(ids.includes('team'))select.add(new Option('全队','team'))
  for(const id of ids.filter(k=>k!=='team').sort((a,b)=>a.localeCompare(b,'en',{numeric:true})))
    select.add(new Option(id.replace('|',' → '),id))
  if([...select.options].some(o=>o.value===last))select.value=last
  drawSpanComparison()
}
el('spanType').onchange=updateSpanTargets
for(const id of ['spanTarget','spanStat','spanBase'])el(id).onchange=drawSpanComparison
function compareSpans(){
  const type=el('spanType').value,target=el('spanTarget').value
  const metric=type+':'+target,statistic=el('spanStat').value,baseline=Number(el('spanBase').value)
  const keys=spanReports.targets[type][target]
  const comparison=studioModel('spans',{baseline,statistic,keys,segments:spanReports.segments.map(s=>({
    segment_ns:s.segment_ns,stats:s.metrics[metric]??null,peaks:keys.map(k=>s.peaks[k]??null)
  }))})
  // Keep display-only fields out of the versioned JSON export.
  const segments=spanReports.segments.map((s,i)=>({...s,value:comparison.rows[i].value,delta:comparison.rows[i].delta}))
  return {report:{metric,statistic,baseline,segments},...comparison}
}
function visitSpanPeak(s,peak){
  const index=data.time.indexOf(peak.first_ns)
  if(index<0)return
  spanDialog.close();markBook.close()
  if(sliceDialog.open)sliceDialog.close()
  markSlice(markBounds(s.annotation))
  if(data.series.has(peak.key))changePanel(panel==='formation'?'formation':'path',peak.key)
  seek(index)
  el('dashboard').scrollIntoView({block:'nearest'})
}
function spanNumber(v){
  return v==null?'—':v!==0&&Math.abs(v)<.00005?v.toExponential(2):fmt(v,4)
}
function drawSpanComparison(){
  if(!spanReports)return
  const {report,rows,maximum,overlap,missing,missing_base}=compareSpans()
  const {metric,baseline,segments}=report,suffix=unit(metric)
  const type=el('spanType').selectedOptions[0].text,target=el('spanTarget').selectedOptions[0].text
  const stat=el('spanStat').selectedOptions[0].text
  set('spanCaption',type+' · '+target+'　'+stat+' ('+suffix+')')
  set('spanLegend','差值 = 当前片段 − 基准片段')
  const bars=el('spanBars')
  bars.replaceChildren()
  const hints=[]
  if(overlap)hints.push('选区有重叠，共享帧会计入各自的统计。')
  if(missing_base)hints.push('基准片段无有效值，无法计算差值。')
  else if(missing)hints.push('部分片段无有效值，缺项显示为「—」。')
  if(data.summary.warnings.includes('raw_components_in_different_frames'))
    hints.push('两侧坐标系不同，请谨慎解释原始位置误差。')
  for(const [i,s] of segments.entries()){
    const a=s.annotation,m=s.metrics[metric],{peak,coverage}=rows[i],base=i===baseline
    const row=part(bars,'div','')
    row.className='spanBar '+a.kind+(base?' isBase':'')
    const visit=part(row,'button','')
    visit.className='spanVisit'
    part(visit,'b',a.name+' ↗')
    part(visit,'small',markKinds[a.kind]+' · '+sliceStamp(markBounds(a)))
    visit.title='#'+(data.time.indexOf(s.segment_ns[0])+1)+' – '+(data.time.indexOf(s.segment_ns[1])+1)+'　'+(a.note||'查看片段')
    visit.onclick=()=>{spanDialog.close();visitMark(a)}
    const scale=part(row,'div','')
    scale.className='spanScale'
    const bar=part(scale,'div','')
    if(s.value!=null){
      const fill=part(bar,'i','')
      if(s.value>0)fill.style.width='max(2px,'+100*s.value/maximum+'%)'
    }else bar.className='noValue'
    const fraction=coverage==null?'—':qPercent(coverage)
    part(scale,'small','有效 '+(m?.valid??0)+' / '+(m?.total??0)+'　'+fraction)
    const score=part(row,'div','')
    score.className='spanScore'
    part(score,'strong',spanNumber(s.value))
    const delta=part(score,'small',base?'基准':s.delta==null?'差值 —':(s.delta>0?'+':'')+spanNumber(s.delta))
    if(!base&&s.delta!=null&&s.delta!==0)delta.className=s.delta<0?'lower':'higher'
    const jump=part(row,'button',peak?'峰值 '+spanNumber(peak.abs)+' ↗':'无峰值')
    jump.className='spanPeak';jump.disabled=!peak
    if(peak){
      jump.title=peak.key+' · '+peak.first_ns+' ns'
      jump.onclick=()=>visitSpanPeak(s,peak)
    }
  }
  set('spanWarning',hints.join(' '))
  showSpanTable(segments)
}
function showSpanTable(segments){
  const header=el('spanHeader'),rows=el('spanRows')
  header.replaceChildren();rows.replaceChildren()
  set('spanContext','原始位置阈值 '+data.summary.threshold_m+' m · 事件按成员计段')
  const columns=[
    ['片段',s=>s.annotation.name],
    ['完整帧',s=>s.complete+' / '+s.frames],
    ['原始 RMSE (m)',s=>spanNumber(s.metrics['raw:team'].rmse)]
  ]
  if(data.ids.length>1)columns.push(['间距 RMSE (m)',s=>spanNumber(s.stability.pair_rmse_m)])
  if(segments[0].rank_loss!=null)columns.push(['降维帧',s=>s.rank_loss],['不可判定帧',s=>s.rank_unknown])
  columns.push(['超限段',s=>s.tracking],['缺测段',s=>s.missing])
  const head=header.insertRow()
  for(const [name] of columns)part(head,'th',name)
  for(const s of segments){
    const row=rows.insertRow()
    for(const [,get] of columns)row.insertCell().textContent=get(s)
  }
}
el('spanJSON').onclick=()=>{
  if(!spanReports)return
  const {version,config,threshold_m}=data.summary,r=singleInput.request
  const report={schema:'moonevo.segment-comparison/1',version,config,threshold_m,
    sync_mode:r.interpolate_ns?'interpolation':r.sync_mode||'one_to_one',interpolate_ns:r.interpolate_ns||null,rotation:r.rotation==='yes',
    ...compareSpans().report}
  download('segment-comparison.json',JSON.stringify(report,null,2))
}
el('spanCSV').onclick=()=>{
  if(!spanReports)return
  const {report:{metric,statistic,baseline,segments},rows}=compareSpans()
  const header=['name','kind','first_frame','last_frame','frames','complete','baseline','metric','statistic','unit',
    'value','delta','valid','total','peak','peak_frame','tracking','missing','pair_rmse_m','rank_loss','rank_unknown','note']
  const csv=segments.map((s,i)=>{
    const a=s.annotation,{lo,hi}=markBounds(a),m=s.metrics[metric],peak=rows[i].peak
    return [a.name,a.kind,lo+1,hi+1,s.frames,s.complete,Number(i===baseline),metric,statistic,unit(metric),
      s.value,s.delta,m?.valid,m?.total,peak?.abs,peak?data.time.indexOf(peak.first_ns)+1:null,
      s.tracking,s.missing,s.stability.pair_rmse_m,s.rank_loss,s.rank_unknown,a.note]
  })
  function cell(v){
    if(typeof v!=='string')return v??''
    // Keep annotation text as text in spreadsheet applications.
    const safe=/^\s*[=+\-@]/.test(v)?"'"+v:v
    return '"'+safe.replaceAll('"','""')+'"'
  }
  download('segment-comparison.csv','\uFEFF'+[header,...csv].map(row=>row.map(cell).join(',')).join('\r\n'))
}
