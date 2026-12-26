// Retain only comparison inputs, never the scene, file objects or indexes.
let comparisonText=''
let pinned=[],comparison,comparisonWorker,preset=true
const family=el('family'),weight=el('weight')
function snapshotRun(label,r){
  const csv=r.csv.split('\n').filter((row,i)=>!i||/^[^,]+,[^,]+,(raw|holdout|relative_position_m|relative_rotation_deg),/.test(row)).join('\n')
  const {config,schema_version,frames,metrics,evaluation_start_ns,evaluation_last_ns}=r.summary
  const anchor='reference:'+config.anchor
  const {method,query,max_gap_ns}=r.summary.sync[anchor]
  const sync={[anchor]:{method,query,max_gap_ns}}
  return {label,summary:{config,schema_version,frames,metrics,sync,evaluation_start_ns,evaluation_last_ns},csv}
}
function cancelComparison(){
  comparisonWorker?.terminate();comparisonWorker=null
  if(preset)pinned=[]
  comparison=null;comparisonText=''
  for(const id of ['scores','segment','compareState'])set(id,'')
  el('runName').value=''
  for(const node of el('compareTable').querySelectorAll('thead,tbody'))node.replaceChildren()
}
function clearComparison(){
  pinned=[];preset=false;cancelComparison()
}
function computeComparison(request,done){
  const w=comparisonWorker=new Worker(workerUrl)
  function finish(result){
    if(w!==comparisonWorker)return
    w.terminate();comparisonWorker=null
    if(result.error){
      set('compareState',result.error.includes('incompatible')?'实验不兼容。请核对来源、时钟、配对方式、查询侧、时间参数、领机、模板和机器人编号。':'无法对比 · '+result.error)
      return
    }
    done(result)
  }
  w.onmessage=e=>finish(e.data)
  w.onerror=()=>finish({error:'计算线程异常'})
  w.postMessage(request)
}
function showComparison(){
  comparisonWorker?.terminate();comparisonWorker=null
  comparison=null;el('bench').hidden=true
  el('pin').disabled=pinned.length>=4
  el('runName').value=(demos[demoName]||'本地实验')+' '+(pinned.length+1)
  if(!pinned.length&&preset&&['tetra','corridor'].includes(demoName)){
    set('compareState','正在生成理想基准…')
    const pass=demoName==='corridor'
    computeComparison({demo:pass?'nominal':'ideal'},ideal=>{
      pinned=[snapshotRun(pass?'同步收拢':'理想参考',ideal),snapshotRun(pass?'9 号滞后 1.2 s':'十机扰动',data)]
      showComparison()
    })
    return
  }
  set('compareHelp',preset&&pinned.length&&demoName==='corridor'?'同一条通道，同一套参考轨迹。只有 9 号机的收拢时间不同。切换到「仿射留出」查看六架跟随机。':preset&&pinned.length?'合成对照 · 理想组把参考轨迹当作实测。切换到「仿射留出」，比较跟随机偏离与整体形变。导入其他轨迹时自动退出示例。':'先加入当前结果，再导入下一次实验并加入。最多 4 组，仅保存在本页内存中，刷新即清空。')
  scoreCards()
  if(pinned.length<2){set('compareState','还需加入 '+(2-pinned.length)+' 组实验。');return}
  set('compareState','正在求各序列的共同有效时间戳…')
  computeComparison({compare:pinned},r=>{
    comparison=r.comparison;comparisonText=r.table
    const prev=tourState?'holdout':family.value
    family.replaceChildren()
    for(const k of Object.keys(comparison.aggregates))family.add(new Option(labels[k],k))
    family.value=Object.hasOwn(comparison.aggregates,prev)?prev:'raw'
    el('bench').hidden=false;renderComparison()
    if(tourState?.step===3)el('advance').disabled=false
  })
}
el('pin').onclick=()=>{
  const name=el('runName').value.trim()
  if(!name||pinned.some(x=>x.label===name)){set('compareState','请填写不重复的实验名称。');return}
  preset=false;pinned.push(snapshotRun(name,data));showComparison()
}
el('unpin').onclick=()=>{clearComparison();showComparison()}
el('tableMd').onclick=()=>download('comparison.md',comparisonText)
el('saveCompare').onclick=()=>download('comparison.json',JSON.stringify(comparison))
family.onchange=weight.onchange=renderComparison
function part(parent,tag,text){
  const node=document.createElement(tag)
  node.textContent=text;parent.append(node);return node
}
function comparisonValue(v,mode){
  if(tourState&&mode==='holdout')return v==null?'—':fmt(v*100,2)+' cm'
  return fmt(v,4)+' '+unit(mode+':')
}
function scoreCards(){
  const scores=el('scores')
  scores.replaceChildren()
  const values=comparison?.aggregates[family.value].map(a=>a[weight.value])
  pinned.forEach(({label},i)=>{
    const card=part(scores,'section','')
    part(card,'b',(i?'实验 '+i+'  /  ':'基准  /  ')+label)
    if(values){
      const v=values[i],base=values[0]
      part(card,'strong',comparisonValue(v,family.value))
      const d=v-base
      const note=tourState?'六架跟随机 · 留出 RMSE':!i?'共同帧 RMSE':v==null||base==null?'无共同得分':'较基准 '+(d>0?'+':'')+fmt(d,4)+' '+unit(family.value+':')
      part(card,'span',note).style.color=!i||!d?dim:d>0?'var(--pink)':mint
    }
    const row=part(card,'div','');row.className='row'
    if(i)part(row,'button','设为基准').onclick=()=>{pinned.unshift(...pinned.splice(i,1));showComparison()}
    part(row,'button','移除').onclick=()=>{preset=false;pinned.splice(i,1);showComparison()}
  })
}
function renderComparison(){
  const mode=family.value,a=comparison.aggregates[mode][0]
  scoreCards()
  const rows=[...comparison.rows,...comparison.pair_rows].filter(x=>x.metric.startsWith(mode+':'))
  const max=rows.reduce((m,r)=>Math.max(m,...r.runs.map(v=>v.rmse)),0)
  set('compareState',a.series+' / '+rows.length+' 条序列 · '+a.samples+' 个共同样本 · '+(weight.value==='equal_series'?'各序列均方误差等权':'各共同样本等权')+' · 下方小字为各自有效帧 / 总帧')
  if(tourState)set('compareState',a.samples+' 个共同样本 · 每架跟随机 '+data.time.length+' 帧 · 下表为单机留出 RMSE')
  const table=el('compareTable'),head=table.querySelector('thead'),body=table.querySelector('tbody')
  head.replaceChildren();body.replaceChildren()
  const header=head.insertRow()
  for(const label of ['序列 ↘','共同 / 并集',...comparison.labels])part(header,'th',label)
  function inspect(row){
    if(tourState){
      set('segment',row.metric.split(':')[1]+' 号机 · '+row.common+' 个共同帧 · 留出 RMSE 从 '+comparisonValue(row.runs[0].rmse,mode)+' 到 '+comparisonValue(row.runs[1].rmse,mode))
      return
    }
    const parts=row.common_segments.slice(0,8).map(s=>s.first_ns+' – '+s.last_ns+' ('+s.frames+' 帧)')
    set('segment',row.metric+'  ·  共同区间 ns '+(row.common_segments.length>8?'（前 8 段，完整结果见 JSON）':'')+'  '+(parts.join('  /  ')||'无')+'  ·  最长连续无效帧  '+row.runs.map((v,i)=>comparison.labels[i]+' '+v.longest_invalid_frames).join(' / '))
  }
  for(const row of rows){
    const tr=body.insertRow()
    if(tourState&&row.metric==='holdout:9')tr.className='highlight'
    part(tr.insertCell(),'button',row.metric.split(':').slice(1).join(':').replace('|',' → ')).onclick=()=>inspect(row)
    const n=tr.insertCell()
    n.textContent=row.common+' / '+row.union_frames
    if(row.common<row.union_frames)n.style.color=gold
    for(const v of row.runs){
      const td=tr.insertCell()
      td.textContent=comparisonValue(v.rmse,mode)
      td.style.setProperty('--size',(max?100*v.rmse/max:0)+'%')
      part(td,'small',v.available+' / '+v.total+' · '+fmt(v.coverage*100,1)+'%')
    }
  }
  if(rows.length)inspect((tourState&&rows.find(r=>r.metric==='holdout:9'))||rows.find(r=>r.common<r.union_frames)||rows[0])
}
