// Store successful inputs, never a mutable form, a cached result or executable HTML.
const library=[],projects=el('projects'),checkedRuns=new Set()
const projectSchema='moonevo.project/1',MiB=1024*1024
const projectFields=['format','estimate_format','alignment','offset_ns','tolerance_ns','rotation','sync_mode','interpolate_ns']
const runTypes={track:'轨迹评估',fleet:'编队分析',multi:'算法对比'}
let singleInput=null,projectBusy=false
function activeInput(){
  const comparing=workspace==='race'||(workspace==='paper'&&el('paperSource').value==='race')
  if(comparing){
    if(race?.source!=='local')return null
    return {type:'multi',names:race.refName,request:{...race.local,alignment:raceFit.value,eval_ns:race.range},
      view:{index:race.i,metric:raceMetric.value,origin:race.origin}}
  }
  if(!data||demoName||!singleInput)return null
  const view={index:frame,metric:metric.value,member:selected,limit:el('limit').value}
  if(panel!=='compare')view.panel=panel
  if(panel==='matrix')Object.assign(view,{pairKey,pairType:pairType.value})
  if(sliceRange)view.segment_ns=[data.time[sliceRange.lo],data.time[sliceRange.hi]]
  const annotations=exportMarks()
  if(annotations.length)view.annotations=annotations
  return {...singleInput,view}
}
function projectMessage(s){set('projectStatus',s)}
function checkProject(ok,message='项目结构或参数无效'){
  if(!ok)throw Error(message)
}
function readMarks(marks){
  checkProject(Array.isArray(marks)&&marks.length<=32,'标注应为数组，每次实验最多 32 条。')
  const names=new Set(),ranges=new Set()
  return Array.from(marks,mark=>{
    const {name,kind,note,segment_ns:bounds}=mark||{}
    checkProject(typeof name==='string'&&name.trim()&&name.trim().length<=40,'标注名称应为 1–40 个字符。')
    checkProject(['normal','issue','recovery','other'].includes(kind),'标注类型无效。')
    checkProject(typeof note==='string'&&note.length<=240,'标注备注应为不超过 240 个字符的文本。')
    checkProject(Array.isArray(bounds)&&bounds.length===2,'标注需要起止时间。')
    const [lo,hi]=Array.from(bounds,t=>{
      checkProject(typeof t==='string'&&/^-?\d{1,19}$/.test(t),'标注时间应为整数纳秒字符串。')
      const ns=BigInt(t)
      checkProject(BigInt.asIntN(64,ns)===ns,'标注时间超出 Int64 范围。')
      return ns
    })
    checkProject(lo<=hi,'标注结束时间不能早于开始时间。')
    const label=name.trim(),range=String(lo)+':'+String(hi)
    checkProject(!names.has(label),'标注名称重复。')
    checkProject(!ranges.has(range),'标注时间范围重复。')
    names.add(label);ranges.add(range)
    return {name:label,kind,note,segment_ns:[String(lo),String(hi)]}
  })
}
function readRun(run){
  const {type,name,note,request:q,names,view:v}=run
  const str=(x,n)=>typeof x==='string'&&x.length<=n
  const choice=(id,x)=>[...el(id).options].some(o=>o.value===x)
  const time=x=>str(x,21)&&/^-?\d+$/.test(x)
  const text=x=>str(x,16*MiB)&&x.length&&new Blob([x]).size<=16*MiB
  checkProject(Object.hasOwn(runTypes,type)&&typeof type==='string'&&str(name,64)&&name.trim()&&str(note,240))
  checkProject(q&&text(q.reference)&&str(names?.reference,512)&&names.reference)
  checkProject(Number.isSafeInteger(v?.index)&&v.index>=0&&str(v.metric,512))
  checkProject(str(q.tolerance_ns,32))
  // Rebuild requests from an allowlist. Never forward an archive's worker commands.
  const request={reference:q.reference},view={index:v.index,metric:v.metric}
  const safeNames={reference:names.reference}
  if(type==='multi'){
    checkProject(v.annotations===undefined,'算法对比不支持实验标注。')
    checkProject(choice('raceRefType',q.format)&&choice('raceEstType',q.estimate_format)&&choice('raceFit',q.alignment))
    checkProject(Array.isArray(q.algorithms)&&q.algorithms.length>=2&&q.algorithms.length<=4)
    checkProject(time(v.origin)&&Array.isArray(q.eval_ns)&&(q.eval_ns.length===0||q.eval_ns.length===2&&q.eval_ns.every(time)))
    view.origin=v.origin
    Object.assign(request,{format:q.format,estimate_format:q.estimate_format,alignment:q.alignment,tolerance_ns:q.tolerance_ns,
      eval_ns:q.eval_ns,algorithms:q.algorithms.map(a=>{
        checkProject(str(a.label,512)&&a.label&&text(a.text))
        return {label:a.label,text:a.text}
      })})
  }else{
    checkProject(str(v.member,512)&&str(v.limit,64)&&str(names.estimate,512)&&names.estimate&&text(q.estimate))
    checkProject(str(q.threshold_m,64)&&Number.isFinite(+q.threshold_m)&&+q.threshold_m>=1e-9)
    for(const k of projectFields){
      checkProject(str(q[k],64)&&(el(k).tagName!=='SELECT'||choice(k,q[k])))
      request[k]=q[k]
    }
    request.threshold_m=q.threshold_m;request.estimate=q.estimate
    safeNames.estimate=names.estimate
    if(q.config!==undefined){
      checkProject(text(q.config)&&str(names.config,512)&&names.config)
      request.config=q.config;safeNames.config=names.config
    }
    view.member=v.member;view.limit=v.limit
    if(v.panel!==undefined){
      checkProject(['path','formation','matrix'].includes(v.panel),'实验面板无效。')
      view.panel=v.panel
      if(v.panel==='matrix'){
        checkProject(str(v.pairKey,1025)&&/^[^|:]+\|[^|:]+$/.test(v.pairKey)&&choice('pairType',v.pairType),'矩阵机对或指标无效。')
        view.pairKey=v.pairKey;view.pairType=v.pairType
      }
    }
    if(v.annotations!==undefined)view.annotations=readMarks(v.annotations)
    if(v.segment_ns!==undefined){
      const bounds=v.segment_ns
      checkProject(Array.isArray(bounds)&&bounds.length===2&&bounds.every(time)&&
        BigInt(bounds[0])<=BigInt(bounds[1]),'片段时间范围无效')
      view.segment_ns=bounds
    }
  }
  return {type,name:name.trim(),note,request,names:safeNames,view}
}
function projectFile(runs){
  return JSON.stringify({schema:projectSchema,title:el('archiveTitle').value.trim(),studio:document.querySelector('footer span').textContent,runs})
}
function appendRuns(runs){
  checkProject(library.length+runs.length<=24,'当前项目最多容纳 24 次实验。')
  const names=new Set(library.map(r=>r.name))
  for(const run of runs){
    const base=run.name
    for(let i=2;names.has(run.name);i++)run.name=base.slice(0,58)+' ('+i+')'
    names.add(run.name)
  }
  let bytes=1024
  for(const run of [...library,...runs]){
    bytes+=new Blob([JSON.stringify(run)]).size+1
    checkProject(bytes<=128*MiB,'项目超过 128 MiB，请分开保存。')
  }
  library.push(...runs);listRuns()
}
function listRuns(){
  const holder=el('runList')
  holder.replaceChildren()
  set('runCount','项目内实验 · '+library.length)
  set('projectButton','实验项目'+(library.length?' · '+library.length:''))
  el('emptyProject').disabled=el('saveArchive').disabled=!library.length
  function count(){
    el('compareRuns').disabled=checkedRuns.size<2||checkedRuns.size>4
    set('compareRuns','对比所选 · '+checkedRuns.size)
  }
  for(const run of library){
    const row=part(holder,'article',''),box=part(row,'input',''),label=part(row,'label','')
    row.className='row wrap'
    box.type='checkbox';box.disabled=run.type==='multi';box.checked=checkedRuns.has(run)
    box.id='savedRun'+library.indexOf(run);label.htmlFor=box.id
    box.onchange=()=>{if(box.checked)checkedRuns.add(run);else checkedRuns.delete(run);count()}
    part(label,'strong',run.name)
    const q=run.request
    part(label,'small',runTypes[run.type]+'　·　'+run.names.reference+' → '+(run.names.estimate||q.algorithms.map(a=>a.label).join(' / ')))
    if(run.view.annotations?.length)part(label,'small',run.view.annotations.length+' 条标注')
    if(run.note)part(label,'small',run.note)
    const restore=part(row,'button','复算')
    restore.className='restore';restore.onclick=()=>restoreRun(run)
    part(row,'button','移除').onclick=()=>{
      if(!confirm('从本页项目移除「'+run.name+'」？已下载的文件不受影响。'))return
      library.splice(library.indexOf(run),1);checkedRuns.delete(run);listRuns();projectMessage('')
    }
  }
  count()
}
el('projectButton').onclick=()=>{
  stop();raceStop()
  const input=activeInput()
  el('capture').hidden=!input
  if(input){
    el('batchBox').hidden=input.type==='multi'
    el('projectName').value=runTypes[input.type]+' '+(library.length+1)
    el('projectNote').value=''
    set('captureInfo',input.names.reference+' → '+(input.names.estimate||input.request.algorithms.map(a=>a.label).join(' / ')))
  }
  listRuns();projectMessage('');projects.showModal()
}
el('addRun').onclick=()=>{
  try{
    const input=activeInput()
    checkProject(input,'请先完成本地分析。')
    const name=el('projectName').value.trim()
    checkProject(name,'请填写实验名称。')
    const run=readRun({...input,name,note:el('projectNote').value.trim()})
    appendRuns([run]);el('capture').hidden=true
    if(run.view.annotations)projectMarkRevisions.set(run.view,markRevision)
    projectMessage('已加入「'+run.name+'」。请下载项目以便下次打开。')
  }catch(e){projectMessage(e.message)}
}
el('emptyProject').onclick=()=>{
  if(!confirm('清空本页项目中的所有实验？未下载的项目记录将丢失。当前分析和磁盘文件不受影响。'))return
  library.length=0;el('archiveTitle').value='';checkedRuns.clear();listRuns();projectMessage('已清空项目。')
}
el('saveArchive').onclick=()=>{
  const name=(el('archiveTitle').value.trim()||library[0].name).replace(/[^\p{L}\p{N}_-]/gu,'_')
  download(name+'.moonevo.json',projectFile(library))
  for(const run of library){
    const revision=projectMarkRevisions.get(run.view)
    if(revision)revision.saved=true
  }
  projectMessage('已请求下载 '+library.length+' 次实验，请确认文件已保存。')
}
el('openArchive').onclick=()=>el('loadArchive').click()
async function projectJob(job){
  if(projectBusy)return
  projectBusy=true
  projectMessage('')
  const controls=[...projects.querySelectorAll('input,button')].filter(b=>!b.disabled)
  controls.forEach(b=>b.disabled=true)
  try{await job()}catch(e){projectMessage(e.message)}
  finally{projectBusy=false;controls.forEach(b=>b.disabled=false);listRuns()}
}
projects.oncancel=e=>{if(projectBusy)e.preventDefault()}
el('loadArchive').onchange=e=>{
  const inputs=[...e.target.files];e.target.value=''
  if(!inputs.length)return
  projectJob(async()=>{
    checkProject(inputs.length<=24&&inputs.reduce((n,f)=>n+f.size,0)<=128*MiB,'一次最多打开 24 个文件，共 128 MiB。')
    const runs=[]
    let title=''
    for(const f of inputs){
      let file
      const text=await readUtf8File(f)
      try{file=JSON.parse(text)}catch{throw Error(f.name+' 无法读取，请选择完整的项目 JSON。')}
      checkProject(file?.schema===projectSchema&&Array.isArray(file.runs)&&file.runs.length&&file.runs.length<=24,'不支持的项目格式或版本。')
      if(!library.length&&inputs.length===1&&typeof file.title==='string')title=file.title.slice(0,64)
      for(const run of file.runs)runs.push(readRun(run))
    }
    appendRuns(runs)
    if(title)el('archiveTitle').value=title
    projectMessage('已导入 '+runs.length+' 次实验。点击复算或勾选多组对比。')
  })
}
function restoreFiles(id,list){
  const dt=new DataTransfer()
  for(const [name,text] of list)dt.items.add(new File([text],name))
  el(id).files=dt.files;el(id).onchange()
}
function restoreRun(item,group){
  if(item.type==='multi')loadRace(item)
  else run('',item,group)
}
function restoreDraft(item){
  projects.close()
  const {type,names,request:q}=item
  task=type
  if(type==='multi'){
    restoreFiles('raceRef',[[names.reference,q.reference]])
    restoreFiles('raceEst',q.algorithms.map(a=>[a.label,a.text]))
    el('raceRefType').value=q.format;el('raceEstType').value=q.estimate_format;el('raceTol').value=q.tolerance_ns
    el('raceDraftFit').value=q.alignment
    return
  }
  for(const k of projectFields)el(k).value=q[k]
  for(const k of ['reference','estimate','config'])restoreFiles(k,q[k]?[[names[k],q[k]]]:[])
}
function restorePlayhead(view){
  if(data.ids.includes(view.member))selected=view.member
  if(data.series.has(view.metric))metric.value=view.metric
  el('limit').value=view.limit
  frame=Math.min(view.index,seconds.length-1)
  restoreMarks(view.annotations||[],projectMarkRevisions.get(view))
  if(view.segment_ns){
    const [lo,hi]=view.segment_ns.map(t=>data.time.indexOf(t))
    if(lo>=0&&hi>=lo)markSlice({lo,hi})
  }
  // Older projects have no panel. Keep the default if the selected pair
  // or orientation metric is unavailable in the recomputed experiment.
  if(view.panel==='matrix'&&Object.hasOwn(data.vectors,view.pairKey)&&
    [...pairType.options].some(o=>o.value===view.pairType&&!o.disabled)){
    pairKey=view.pairKey;pairType.value=view.pairType
    changePanel('matrix')
  }else if(view.panel==='path'||(view.panel==='formation'&&formationReady())){
    changePanel(view.panel,metric.value)
  }else selectSeries()
}
function recompute(run,validateOnly=false){
  return new Promise((resolve,reject)=>{
    const worker=new Worker(workerUrl)
    worker.onmessage=({data:r})=>{
      worker.terminate()
      if(r.error)reject(Error(run.name+' · '+r.error))
      else if(validateOnly)resolve()
      else {
        try{resolve(snapshotRun(run.name,r))}catch(e){reject(e)}
      }
    }
    worker.onerror=e=>{worker.terminate();reject(Error(e.message))}
    worker.postMessage(run.request)
  })
}
el('batchAdd').onclick=()=>el('batchFiles').click()
el('batchFiles').onchange=e=>{
  const inputs=[...e.target.files],base=activeInput()
  e.target.value=''
  if(!inputs.length||!base||base.type==='multi')return
  projectJob(async()=>{
    checkProject(inputs.length+library.length<=24,'当前项目最多容纳 24 次实验。')
    const runs=[]
    let bytes=0
    for(const file of inputs){
      projectMessage('正在验证 '+(runs.length+1)+' / '+inputs.length+'　'+file.name)
      checkProject(file.size<=16*MiB,file.name+' 超过 16 MiB。')
      bytes+=file.size
      checkProject(bytes<=128*MiB,'估计文件总计超过 128 MiB。')
      const estimate=await readUtf8File(file)
      const item=readRun({...base,name:file.name.slice(0,64),note:el('projectNote').value.trim(),
        request:{...base.request,estimate},names:{...base.names,estimate:file.name},
        view:{...base.view,index:0,segment_ns:undefined,annotations:undefined}})
      await recompute(item,true)
      runs.push(item)
    }
    appendRuns(runs)
    projectMessage('已验证并加入 '+runs.length+' 份估计。请下载项目保存。')
  })
}
el('compareRuns').onclick=()=>projectJob(async()=>{
  const runs=[...checkedRuns],group=[]
  for(const run of runs.slice(1)){
    projectMessage('正在复算 '+(group.length+1)+' / '+runs.length+'　'+run.name)
    group.push(await recompute(run))
  }
  restoreRun(runs[0],{first:runs[0].name,others:group})
})
