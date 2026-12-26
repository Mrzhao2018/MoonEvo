// Milliseconds are an input convenience. Preserve every nanosecond in requests,
// displayed candidates, and the absolute offset written back to a local draft.
function offsetMs(ns){
  const n=BigInt(ns),v=n<0n?-n:n
  const tail=String(v%1000000n).padStart(6,'0').replace(/0+$/,'')
  return (n<0n?'-':'')+String(v/1000000n)+(tail?'.'+tail:'')
}
function offsetGrid(){
  function read(id){
    const s=el(id).value.trim()
    const m=/^([+-]?)(\d{1,13})(?:\.(\d{1,6}))?$/.exec(s)
    if(!m)throw Error('请用十进制毫秒，最多 6 位小数（1 ns）。')
    const v=BigInt(m[2])*1000000n+BigInt((m[3]||'').padEnd(6,'0'))
    return m[1]==='-'?-v:v
  }
  const a=read('offsetMin'),b=read('offsetMax'),step=read('offsetStep')
  if(a>=b||a>0n||b<0n||step<=0n||a%step||b%step)
    throw Error('区间须包含 0，起点小于终点，两端均为正步长的整数倍。')
  if((b-a)/step>100n)throw Error('最多 101 个候选，请增大步长或缩小范围。')
  const list=[]
  for(let dt=a;dt<=b;dt+=step)list.push(String(dt))
  const gap=el('offsetGap').value.trim()?read('offsetGap'):null
  if(gap!==null&&gap<=0n)throw Error('请填写正的插值上限，或留空关闭插值。')
  return {offsets_ns:list,interpolate_ns:gap===null?'':String(gap)}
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
  const unsigned=s=>/^\+?\d+$/.test(s)
  const reason=!r.count||!e.count?'该成员缺少一侧轨迹，请核对编号。':
    quality.nominal_time?'KITTI 仅有名义时间，无法分析时钟偏移。':
    request.sync_mode==='evo'?'请在导入时切换到一对一配对，或使用有界插值。':
    !unsigned(c.tolerance_ns)||!unsigned(c.max_span_ns)?'请将近邻容差和跨度上限设为非负整数纳秒。':
    request.interpolate_ns&&(!unsigned(request.interpolate_ns)||!BigInt(request.interpolate_ns))?'请将插值上限设为正整数纳秒，或留空关闭。':
    c.reference[0].frame!==c.estimate[0].frame?'请先将两侧原始位置转换到相同坐标系。':''
  el('offsetControls').hidden=el('offsetNote').hidden=!!reason
  el('offsetDetails').open=false
  el('offsetApply').hidden=!draft||!!request.config
  if(reason){
    set('offsetPolicy','')
    set('offsetStatus',reason)
    return
  }
  const step=BigInt(r.period_ns||e.period_ns||'1000000')
  const radius=step*BigInt(Math.min(6,Math.max(1,Math.floor((r.count-1)/3))))
  el('offsetMin').value=offsetMs(-radius)
  el('offsetMax').value=offsetMs(radius)
  el('offsetStep').value=offsetMs(step)
  el('offsetGap').value=request.interpolate_ns?offsetMs(request.interpolate_ns):''
  const policy=c.tolerance_ns==='0'?'精确匹配':'一对一 · 容差 '+offsetMs(c.tolerance_ns)+' ms · 跨度上限 '+offsetMs(c.max_span_ns)+' ms'
  set('offsetPolicy','当前估计偏移 '+offsetMs(c.estimate[0].offset_ns)+' ms　/　留空采用'+policy+'，填写上限改用有界插值')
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
  const baseline=rows.find(row=>row.offset_ns==='0')
  const values=rows.map(row=>row.common_rmse_m)
  const peak=common?Math.max(...values)||1:null,min=common?Math.min(...values):null
  const winners=common?rows.filter(row=>Math.abs(row.common_rmse_m-min)<=1e-12*Math.max(1,min)):[]
  const best=winners.length===1?winners[0]:null
  const gapChanged=BigInt(scan.interpolate_ns||0)!==BigInt(diagnostic.request.interpolate_ns||0)
  set('offsetApply',gapChanged?'填入偏移和插值设置':'填入估计偏移')
  set('offsetScale',common?'共同帧 RMSE · 0–'+qNumber(peak)+' m':'共同帧 RMSE · 无数据')
  el('offsetResult').hidden=false
  set('offsetSupport','共同有效 '+common+' / '+total+' 帧 · '+qPercent(common/total))
  set('offsetHeadline',best?'共同帧误差最低　'+offsetMs(best.offset_ns)+' ms':
    common?winners.length+' 个候选并列最低':'无共同有效帧，无法排名')
  const hints=[]
  if(!common)hints.push('可缩小范围或调整插值上限。各自 RMSE 使用不同帧，不能直接比较。')
  else{
    if(common<3||common*2<total)hints.push('共同帧较少，结果可能偏向局部路段。')
    if(best===rows[0]||best===rows.at(-1))hints.push('最低点落在边界，可扩展扫描范围。')
  }
  if(!el('offsetApply').hidden)hints.push('填入会更新整份估计文件的草稿，点击「开始分析」后生效。')
  set('offsetHint',hints.join(' '))

  const chart=el('offsetChart'),body=el('offsetRows'),axis=el('offsetAxis')
  chart.replaceChildren();body.replaceChildren();axis.replaceChildren()
  for(const label of [offsetMs(rows[0].offset_ns),'时间增量 ms',offsetMs(rows.at(-1).offset_ns)])part(axis,'span',label)
  const dots=[]
  for(const [i,row] of rows.entries()){
    const dt=offsetMs(row.offset_ns),ratio=qPercent(row.coverage)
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
    const totalNs=BigInt(diagnostic.config.estimate[0].offset_ns)+BigInt(row.offset_ns)
    diagnostic.totalOffset=String(totalNs)
    set('offsetTotal','估计总偏移　'+totalNs+' ns')
    el('offsetApply').disabled=!row.valid||(row===baseline&&!gapChanged)
    set('offsetPoint',offsetMs(row.offset_ns)+' ms'+(row===baseline?'（基准）':'')+'　覆盖 '+qPercent(row.coverage))
    const delta=common?row.common_rmse_m-baseline.common_rmse_m:0
    set('offsetValue',common?'共同 RMSE '+qNumber(row.common_rmse_m)+' m　较基准 '+(delta>0?'+':'')+qNumber(delta)+' m':
      '各自 RMSE '+qNumber(row.rmse_m)+' m')
  }
  const selected=best||baseline
  pick(selected,rows.indexOf(selected))
}
