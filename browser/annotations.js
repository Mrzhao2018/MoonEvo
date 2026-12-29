// Store user observations separately from computed events. Only timestamps and
// text are serialized. Frame indices are resolved against the active experiment.
const markBook=el('markBook'),markEditor=el('markEditor')
const markKinds={normal:'正常',issue:'异常',recovery:'恢复',other:'其他'}
const markSchema='moonevo.annotations/2'
// Each edit gets a new revision. In-memory snapshots protect only that revision.
// Keep this association outside the serialized project, including on replay.
const projectMarkRevisions=new WeakMap()
let annotations=[],editingMark=null,markRevision={saved:true},markVersion=0
function marksAtRisk(){
  return annotations.length>0&&!markRevision.saved&&
    !library.some(run=>projectMarkRevisions.get(run.view)===markRevision)
}
function canReplaceMarks(){
  return !marksAtRisk()||confirm('当前标注尚未导出或加入项目。继续会清除这些标注。要继续吗？')
}
function exportMarks(){return readMarks(annotations)}
function markBounds(item,time=data.time){
  const [lo,hi]=item.segment_ns.map(t=>time.indexOf(t))
  checkProject(lo>=0&&hi>=lo,'标注「'+item.name+'」的端点不在这次实验的评估时间轴上。')
  return {lo,hi}
}
function restoreMarks(items,revision={saved:true}){
  const checked=readMarks(items)
  for(const m of checked)markBounds(m)
  applyMarks(checked,revision)
}
function applyMarks(checked,revision){
  annotations=checked;markRevision=revision;markVersion++
  refreshMarks()
}
function resetMarks(){
  resetSpanComparison()
  if(markEditor.open)markEditor.close()
  if(markBook.open)markBook.close()
  editingMark=null;annotations=[];markRevision={saved:true};markVersion++
  refreshMarks()
}
function markAt({lo,hi}){
  return annotations.find(m=>m.segment_ns[0]===data.time[lo]&&m.segment_ns[1]===data.time[hi])
}
function activeMark(){return sliceReport&&sliceRange?markAt(sliceRange):undefined}
function updateSliceMark(){
  el('sliceMark').disabled=!sliceReport
  set('sliceMark',activeMark()?'编辑标注':'＋ 标注此段')
}
function refreshMarks(){
  syncMarkChoices()
  const n=annotations.length
  set('markOpen',n?'标注 · '+n:'实验标注')
  el('sliceBook').hidden=!n
  set('sliceBook','标注列表 · '+n)
  updateSliceMark()
  for(const id of ['markTrack','sliceMarkTrack']){
    const node=el(id)
    node.hidden=!n
    node.replaceChildren()
    if(n)drawMarkTrack(node)
  }
  if(markBook.open)showMarkList()
}
function visitMark(item){
  if(cutoff.disabled||!singleInput)return
  if(markBook.open)markBook.close()
  const range=markBounds(item)
  if(sliceDialog.open){runSlice(range);sliceDialog.scrollTop=0}
  else openSlice(range)
}
function markPositions(item){
  const {lo,hi}=markBounds(item),duration=seconds.at(-1)||1
  return {lo,hi,start:seconds[lo]/duration,end:seconds[hi]/duration}
}
function drawMarkTrack(node){
  const entries=annotations.map(m=>({m,...markPositions(m)})).sort((a,b)=>a.start-b.start)
  const lanes=[]
  for(const {m,lo,hi,start,end} of entries){
    const left=Math.min(.974,start),right=Math.min(1,Math.max(end,left+.026))
    let lane=lanes.findIndex(r=>r+.006<=left)
    if(lane<0)lane=lanes.length
    lanes[lane]=right
    const button=part(node,'button',m.name)
    button.className=m.kind
    button.title=markKinds[m.kind]+' · '+m.name+' · '+sliceStamp({lo,hi})
    button.setAttribute('aria-label',button.title)
    button.style.left=left*100+'%'
    button.style.width=(right-left)*100+'%'
    button.style.top=lane*19+'px'
    button.onclick=()=>visitMark(m)
  }
  node.style.height=lanes.length*19+'px'
}
function showMarkList(){
  const list=el('markList')
  list.replaceChildren()
  el('markExport').disabled=!annotations.length
  set('markCount',annotations.length+' 条标注 · '+seconds.length+' 帧')
  el('markChoice').hidden=!annotations.length
  if(!annotations.length){
    part(list,'p','在曲线上拖选范围后点「标注此段」，或在这里标记当前播放帧。')
    return
  }
  for(const m of annotations){
    const {lo,hi,start,end}=markPositions(m)
    const row=part(list,'div','')
    row.className='markRow '+m.kind
    addMarkChoice(row,m)
    const info=part(row,'button','')
    info.className='markVisit'
    const heading=part(info,'div','')
    part(heading,'span',markKinds[m.kind])
    part(heading,'b',m.name)
    part(info,'small',sliceStamp({lo,hi})+'　#'+(lo+1)+(hi===lo?'':' – '+(hi+1)))
    const band=part(info,'div','')
    band.className='markBand'
    const line=part(band,'i','')
    line.style.left='min(calc(100% - 3px),'+start*100+'%)'
    line.style.width=(end-start)*100+'%'
    if(m.note)part(info,'p',m.note)
    info.onclick=()=>visitMark(m)
    const actions=part(row,'div','')
    actions.className='row wrap'
    part(actions,'button','编辑').onclick=()=>editMark({lo,hi},m)
    part(actions,'button','删除').onclick=()=>{
      if(!confirm('删除标注「'+m.name+'」？已下载的文件不受影响。'))return
      restoreMarks(annotations.filter(a=>a!==m),{saved:false})
      set('bookMessage','已删除标注。')
    }
  }
  updateMarkChoices()
}
function openMarkBook(){
  if(!singleInput||cutoff.disabled)return
  stop()
  const names=singleInput.names
  set('bookSource',names.reference?names.reference+' → '+names.estimate:demos[demoName])
  set('bookMessage','')
  set('bookHint','点击标注查看对应片段。切换实验前请导出标注'+(demoName?'。':'，或重新加入项目并下载。'))
  markVersion++;showMarkList()
  markBook.showModal();markBook.scrollTop=0
}
el('sliceBook').onclick=el('markOpen').onclick=openMarkBook
el('markFrame').onclick=()=>editMark({lo:frame,hi:frame})
el('markNew').onclick=()=>editMark((sliceDialog.open&&readSlice())||sliceRange||{lo:0,hi:seconds.length-1})
el('sliceMark').onclick=()=>{if(sliceReport)editMark(sliceRange,activeMark())}
function markDraft(){
  const first=el('markFirst'),last=el('markLast')
  if(!first.validity.valid||!last.validity.valid||first.valueAsNumber>last.valueAsNumber)return null
  return {lo:first.valueAsNumber-1,hi:last.valueAsNumber-1}
}
function previewMark(){
  const range=markDraft()
  set('markSpan',range?sliceStamp(range):'请输入先后有序的帧号（1 至 '+seconds.length+'）')
  el('markSubmit').disabled=!range
  set('markError','')
}
el('markFirst').oninput=el('markLast').oninput=previewMark
function editMark(range,item){
  markVersion++
  editingMark=item
  set('markTitle',item?'编辑标注':range.lo===range.hi?'标注当前帧':'标注片段')
  el('markName').value=item?.name||''
  el('markKind').value=item?.kind||'other'
  el('markNote').value=item?.note||''
  for(const key of ['markFirst','markLast'])el(key).max=seconds.length
  el('markFirst').value=range.lo+1;el('markLast').value=range.hi+1
  previewMark()
  markEditor.showModal()
  el('markName').focus()
}
el('markForm').onsubmit=e=>{
  e.preventDefault()
  const range=markDraft()
  if(!range)return
  const record={name:el('markName').value,kind:el('markKind').value,note:el('markNote').value.trim(),
    segment_ns:[data.time[range.lo],data.time[range.hi]]}
  try{
    const items=editingMark?annotations.map(m=>m===editingMark?record:m):[...annotations,record]
    restoreMarks(items,{saved:false})
    markEditor.close()
    if(markBook.open)set('bookMessage','已保存「'+record.name.trim()+'」。')
    else if(sliceDialog.open&&(range.lo!==sliceRange.lo||range.hi!==sliceRange.hi))runSlice(range)
  }catch(error){set('markError',error.message)}
}
// A matching start/end and sample count alone cannot identify a recording.
// Hash the actual source text and evaluation axis without exporting poses.
async function markAxis(){
  const {request:r}=singleInput,axis=data.time,ids=data.ids
  checkProject(globalThis.crypto?.subtle,'请用本地文件或 HTTPS 打开 Studio 以校验标注来源。')
  const {config:c,sync}=data.summary
  const policy=sync['reference:'+c.anchor]
  const pairing={
    offset_ns:String(BigInt(c.estimate[0].offset_ns)),
    tolerance_ns:String(BigInt(c.tolerance_ns)),
    sync_mode:policy.method||'one_to_one',
    interpolate_ns:policy.max_gap_ns??null
  }
  const hash=async text=>{
    const bytes=await crypto.subtle.digest('SHA-256',new TextEncoder().encode(text))
    return Array.from(new Uint8Array(bytes),v=>v.toString(16).padStart(2,'0')).join('')
  }
  const input=[r.demo||'',r.format||'',r.estimate_format||'',r.reference||'',r.estimate||'',r.config||'',axis.join(',')]
  const parts=[]
  for(const item of input)parts.push(await hash(item))
  return {first_ns:axis[0],last_ns:axis.at(-1),frames:axis.length,ids,pairing,source:await hash(parts.join(''))}
}
el('markExport').onclick=async()=>{
  const token=++markVersion
  try{
    const axis=await markAxis()
    if(token!==markVersion||!markBook.open)return
    download('annotations.json',JSON.stringify({schema:markSchema,axis,annotations:exportMarks()},null,2))
    markRevision.saved=true
  }catch(e){if(token===markVersion)set('bookMessage',e.message)}
}
el('markImport').onclick=()=>el('markFile').click()
el('markFile').onchange=async e=>{
  const file=e.target.files[0],token=++markVersion
  e.target.value=''
  if(!file)return
  try{
    checkProject(file.size<=256*1024,'标注文件超过 256 KiB。')
    const saved=JSON.parse(await readUtf8File(file))
    if(!markBook.open||token!==markVersion)return
    const legacy=saved?.schema==='moonevo.annotations/1'
    checkProject(legacy||saved?.schema===markSchema,'请选择导出的标注 JSON。')
    const a=saved.axis,b=await markAxis()
    if(!markBook.open||token!==markVersion)return
    // Older SLAM demos hashed TUM strings generated by the host's Math
    // functions. Both observed versions refer to the same built-in loop.
    const oldLoop=singleInput.request.demo==='slam'&&[
      '9bb82e0a37aa975a106630bac6fdf5778dd3d1073eb3e9f2c89b48ae74143793',
      '01ddf19a401297f1c837ffb62c536a36bb36e2ddce9f3acd3437e44413363afc'
    ].includes(a?.source)
    checkProject((a?.source===b.source||oldLoop)&&a.first_ns===b.first_ns&&a.last_ns===b.last_ns&&a.frames===b.frames&&
      JSON.stringify(a.ids)===JSON.stringify(b.ids),'输入来源、成员或时间轴与当前实验不一致。')
    checkProject(Array.isArray(saved.annotations),'标注应为数组。')
    const count=saved.annotations.length
    const merged=readMarks([...annotations,...saved.annotations])
    for(const m of merged)markBounds(m)
    const labels={offset_ns:'估计偏移',tolerance_ns:'近邻容差',sync_mode:'配对模式',interpolate_ns:'插值上限'}
    const changed=Object.keys(labels).filter(key=>a.pairing?.[key]!==b.pairing[key]).map(key=>labels[key])
    const mismatch=legacy||changed.length>0
    if(mismatch&&count){
      const reason=legacy?'旧版标注未记录时间配对参数。':'时间配对参数不一致（'+changed.join('、')+'）。'
      if(!confirm(reason+'相同帧可能对应不同的估计样本。仍要导入标注吗？')){
        set('bookMessage','已取消导入，原标注保持不变。')
        return
      }
    }
    if(count)applyMarks(merged,{saved:!mismatch&&!annotations.length})
    set('bookMessage','已导入 '+count+' 条标注。')
  }catch(error){
    if(markBook.open&&token===markVersion)set('bookMessage',error.message)
  }
}
