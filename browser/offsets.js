// Pass only controls and summary rows. Keep the potentially long list of
// common timestamps and the original files out of the synchronous UI model.
function offsetGrid(){
  return studioModel('grid',['offsetMin','offsetMax','offsetStep','offsetGap'].map(id=>el(id).value.trim()))
}
function qualityPage(offsets){
  el('qualityStats').hidden=offsets
  el('offsetPanel').hidden=!offsets
  el('qualityTab').setAttribute('aria-pressed',!offsets)
  el('offsetTab').setAttribute('aria-pressed',offsets)
}
el('qualityTab').onclick=()=>qualityPage(false)
el('offsetTab').onclick=()=>qualityPage(true)

function clearOffsets(){
  stopDiagnosticJob()
  diagnostic.scan=null
  el('offsetRun').disabled=false
  el('offsetResult').hidden=true
  el('offsetStatus').classList.remove('error')
  set('offsetStatus','保留 0 ms 作为基准，最多 101 个候选。')
}
for(const key of ['offsetMin','offsetMax','offsetStep','offsetGap'])el(key).oninput=clearOffsets
function prepareOffsets(){
  clearOffsets()
  const {config:c,quality,request,id,draft}=diagnostic
  const {reference:r,estimate:e}=quality.robots[id]
  const defaults=studioModel('defaults',{
    count:r.count,estimates:e.count,nominal:quality.nominal_time,evo:request.sync_mode==='evo',
    same_frame:c.reference[0].frame===c.estimate[0].frame,
    tolerance:c.tolerance_ns,span:c.max_span_ns,offset:c.estimate[0].offset_ns,
    period:r.period_ns||e.period_ns||'1000000',gap:request.interpolate_ns||''
  })
  const {reason}=defaults
  el('offsetControls').hidden=el('offsetNote').hidden=!!reason
  el('offsetDetails').open=false
  el('offsetApply').hidden=!draft||!!request.config
  if(reason){
    set('offsetPolicy','')
    set('offsetStatus',reason)
    return
  }
  el('offsetMin').value=defaults.min
  el('offsetMax').value=defaults.max
  el('offsetStep').value=defaults.step
  el('offsetGap').value=defaults.gap
  const policy=defaults.tolerance==='0'?'精确匹配':'一对一 · 容差 '+defaults.tolerance+' ms · 跨度上限 '+defaults.span+' ms'
  set('offsetPolicy','当前估计偏移 '+defaults.current+' ms　/　留空采用'+policy+'，填写上限改用有界插值')
}
el('offsetRun').onclick=()=>{
  clearOffsets()
  const {request,id}=diagnostic
  function fail(message){
    el('offsetRun').disabled=false
    el('offsetStatus').classList.add('error')
    set('offsetStatus',message)
  }
  try{
    const {offsets_ns,interpolate_ns}=offsetGrid()
    el('offsetRun').disabled=true
    set('offsetStatus','正在比较 '+offsets_ns.length+' 个候选…')
    diagnosticJob({...request,inspect:'offsets',member:id,offsets_ns,interpolate_ns},({scan})=>{
      el('offsetRun').disabled=false
      set('offsetStatus','')
      showOffsets(scan)
    },fail)
  }catch(e){fail(e.message)}
}
el('saveScan').onclick=()=>{
  const {id,config,scan}=diagnostic
  download('scan.json',JSON.stringify({config,scans:{[id]:scan}},null,2))
}
el('offsetApply').onclick=()=>{
  if(!diagnostic.draft||diagnostic.request.config||!diagnostic.scan)return
  const field=el('offset_ns')
  field.value=diagnostic.totalOffset
  el('interpolate_ns').value=diagnostic.scan.interpolate_ns??''
  field.closest('details').open=true
  changed();qualityDialog.close()
  field.focus()
}
function showOffsets(scan){
  diagnostic.scan=scan
  const {rows,common,total}=scan
  const review=studioModel('review',{
    rows,common,total,base:diagnostic.config.estimate[0].offset_ns,
    gap:scan.interpolate_ns||'0',original:diagnostic.request.interpolate_ns||'0'
  })
  const {labels,peak,gapChanged}=review
  const baseline=rows[review.baseline],best=review.best==null?null:rows[review.best]
  set('offsetApply',gapChanged?'填入偏移和插值设置':'填入估计偏移')
  set('offsetScale',common?'共同帧 RMSE · 0–'+qNumber(peak)+' m':'共同帧 RMSE · 无数据')
  el('offsetResult').hidden=false
  set('offsetSupport','共同有效 '+common+' / '+total+' 帧 · '+qPercent(common/total))
  set('offsetHeadline',best?'共同帧误差最低　'+labels[review.best]+' ms':
    common?review.count+' 个候选并列最低':'无共同有效帧，无法排名')
  const hints=[]
  if(!common)hints.push('可缩小范围或调整插值上限。各自 RMSE 使用不同帧，不能直接比较。')
  else{
    if(review.sparse)hints.push('共同帧较少，结果可能偏向局部路段。')
    if(review.boundary)hints.push('最低点落在边界，可扩展扫描范围。')
  }
  if(!el('offsetApply').hidden)hints.push('填入会更新整份估计文件的草稿，点击「开始分析」后生效。')
  set('offsetHint',hints.join(' '))

  const chart=el('offsetChart'),body=el('offsetRows'),axis=el('offsetAxis')
  chart.replaceChildren();body.replaceChildren();axis.replaceChildren()
  for(const label of [labels[0],'时间增量 ms',labels.at(-1)])part(axis,'span',label)
  const dots=[]
  for(const [i,row] of rows.entries()){
    const dt=labels[i],ratio=qPercent(row.coverage)
    const current=qNumber(row.common_rmse_m)
    const button=part(chart,'button','')
    button.title=dt+' ms · 共同 RMSE '+current+' m · 覆盖 '+ratio
    button.setAttribute('aria-label',button.title)
    if(row===baseline)button.classList.add('baseline')
    if(row===best)button.classList.add('lowest')
    if(common){
      const y=82-74*row.common_rmse_m/peak
      dots.push((i+.5)*100/rows.length+','+y)
      part(button,'i','').style.top=y+'px'
    }
    part(button,'span','').style.height=32*row.coverage+'px'
    const tr=part(body,'tr','')
    const select=part(part(tr,'td',''),'button',dt)
    for(const cell of [row.valid,ratio,qNumber(row.rmse_m),current])part(tr,'td',cell)
    button.onclick=select.onclick=()=>pick(row,i)
  }
  if(common){
    const ns='http://www.w3.org/2000/svg'
    const svg=document.createElementNS(ns,'svg'),line=document.createElementNS(ns,'polyline')
    svg.setAttribute('viewBox','0 0 100 90')
    svg.setAttribute('preserveAspectRatio','none')
    line.setAttribute('points',dots.join(' '))
    svg.append(line);chart.append(svg)
  }
  function pick(row,i){
    for(const [j,tr] of [...body.rows].entries()){
      chart.children[j].setAttribute('aria-pressed',i===j)
      tr.classList.toggle('picked',i===j)
    }
    const totalNs=review.totals[i]
    diagnostic.totalOffset=totalNs
    set('offsetTotal','估计总偏移　'+totalNs+' ns')
    el('offsetApply').disabled=!row.valid||(row===baseline&&!gapChanged)
    set('offsetPoint',labels[i]+' ms'+(row===baseline?'（基准）':'')+'　覆盖 '+qPercent(row.coverage))
    const delta=common?row.common_rmse_m-baseline.common_rmse_m:0
    set('offsetValue',common?'共同 RMSE '+qNumber(row.common_rmse_m)+' m　较基准 '+(delta>0?'+':'')+qNumber(delta)+' m':
      '各自 RMSE '+qNumber(row.rmse_m)+' m')
  }
  const selected=best||baseline
  pick(selected,rows.indexOf(selected))
}
