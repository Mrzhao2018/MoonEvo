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
// Input limits count UTF-16 units. Avoid cutting a pair, and repair lone
// surrogates left in names by earlier Studio exports before MoonBit decodes them.
function projectLabel(value,limit=Infinity){
  if(typeof value!=='string')return value
  const s=value.length>limit?value.slice(0,limit).replace(/[\uD800-\uDBFF]$/,''):value
  return s.toWellFormed?.()??s.replace(/[\uD800-\uDFFF]/gu,'\uFFFD')
}
// Keep file payloads in the browser. Only project metadata and the current
// selector values cross the synchronous MoonBit model boundary.
// Bound work before encoding untrusted metadata. The model validates the
// individual field limits and types, including invalid null placeholders.
function projectField(value){
  if(value===undefined||typeof value==='number')return value
  return typeof value==='string'&&value.length<=1025?value:null
}
function projectPick(src,keys){
  return Object.fromEntries(keys.map(k=>{
    const v=src?.[k]
    return [k,(k==='segment_ns'||k==='eval_ns')&&Array.isArray(v)&&v.length<=2?
      v.map(projectField):projectField(v)]
  }))
}
function projectMarks(items){
  if(!Array.isArray(items)||items.length>32)return null
  return items.map(item=>projectPick(item,['name','kind','note','segment_ns']))
}
function readMarks(marks){
  return studioModel('marks',projectMarks(marks))
}
function readRun(run){
  const {type,name,note,request:q,names,view:v}=run||{}
  function text(x){
    checkProject(typeof x==='string'&&x.length&&x.length<=16*MiB&&new Blob([x]).size<=16*MiB)
    return x
  }
  const multi=type==='multi',files={reference:text(q?.reference)}
  const selectors=multi?['raceRefType','raceEstType','raceFit']:[...projectFields,'pairType']
  const choices=Object.fromEntries(selectors.filter(id=>el(id).options)
    .map(id=>[id,Array.from(el(id).options,o=>o.value)]))
  const request=projectPick(q,multi?['format','estimate_format','alignment','tolerance_ns','eval_ns']:
    [...projectFields,'threshold_m'])
  const view=projectPick(v,multi?['index','metric','origin']:
    ['index','metric','member','limit','panel','pairKey','pairType','segment_ns'])
  if(v?.annotations!==undefined)view.annotations=projectMarks(v.annotations)
  const estimates=[]
  if(multi){
    checkProject(Array.isArray(q.algorithms)&&q.algorithms.length<=4)
    request.algorithms=q.algorithms.map(a=>{
      estimates.push(text(a?.text))
      return {label:projectField(a.label)}
    })
  }else{
    files.estimate=text(q.estimate)
    if(q.config!==undefined)files.config=text(q.config)
  }
  const fileNames=Object.fromEntries(Object.keys(files).map(k=>[k,projectField(names?.[k])??null]))
  const clean=studioModel('archive',{type:projectField(type),name:projectLabel(projectField(name)),
    note:projectField(note),request,view,names:fileNames,choices})
  Object.assign(clean.request,files)
  if(multi)clean.request.algorithms.forEach((a,i)=>a.text=estimates[i])
  return clean
}
function projectFile(runs){
  return JSON.stringify({schema:projectSchema,title:el('archiveTitle').value.trim(),studio:document.querySelector('footer span').textContent,runs})
}
function appendRuns(runs){
  checkProject(library.length+runs.length<=24,'当前项目最多容纳 24 次实验。')
  const names=new Set(library.map(r=>r.name))
  for(const run of runs){
    const base=run.name
    for(let i=2;names.has(run.name);i++){
      const suffix=' ('+i+')'
      run.name=projectLabel(base,64-suffix.length)+suffix
    }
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
      if(!library.length&&inputs.length===1&&typeof file.title==='string')title=projectLabel(file.title,64)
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
      const item=readRun({...base,name:projectLabel(file.name,64),note:el('projectNote').value.trim(),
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
