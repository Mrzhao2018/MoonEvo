let task='track'
const layouts={
  track:['准备一对轨迹','参考文件放真值或计划路径，估计文件放定位或实测结果。单目轨迹尺度未知时可选 Sim(3)。','在误差曲线上点击峰值，对照对应帧的参考与估计位置，再到科研报告导出指标。'],
  fleet:['把成员放在同一份 CSV 里','参考和估计各一份。用相同的 robot_id 标记同一成员。共享配准保留机间关系，四领机配置仅用于仿射分析。','点选成员追踪误差，设置间距阈值定位过近时刻，打开机间矩阵比较各机对。'],
  multi:['用同一段路比较算法','参考和每个算法各一条轨迹，统一时钟。一次选中 2–4 份同格式估计，文件名用作算法名。参考帧数 × 算法数 ≤ 40,000。','核对覆盖率，框选曲线上的同一段时间，比较各算法在共同有效帧上的误差。']
}
function formatGuide(){
  const kind=el(task==='multi'?'raceRefType':'format').value
  const rows=[],fleet=task==='fleet'
  if(kind==='csv')rows.push('t_ns,robot_id,x,y,z')
  for(const [i,[x,y]] of [[0,0],[1,0],[1,1],[0,1]].entries()){
    if(kind==='csv'){
      rows.push([i*1e9,'A',x,y,0].join(','))
      if(fleet)rows.push([i*1e9,'B',x+2,y,0].join(','))
    }else if(kind==='tum')rows.push([i,x,y,0,0,0,0,1].join(' '))
    else if(kind==='kitti')rows.push([1,0,0,x,0,1,0,y,0,0,1,0].join(' '))
    else rows.push([i*1e9,x,y,0,1,0,0,0,...Array(9).fill(0)].join(','))
  }
  set('sampleType',kind.toUpperCase()+' · 参考文件')
  set('template',rows.slice(0,4).join('\n'))
  const tips={csv:'时间用整数纳秒，位置用米。每个成员的时间严格递增，可追加 qx,qy,qz,qw。',tum:'时间用秒，位置用米，四元数顺序为 qx qy qz qw。',kitti:'每行展开 3×4 位姿矩阵，两侧按行对齐，名义频率 10 Hz。',euroc:'17 列真值，时间用纳秒，四元数实部在前。'}
  set('formatTips',tips[kind]+(task==='multi'?'':' 点「检查数据」预览时间轴。')+' 每份 ≤ 16 MiB。'+(kind==='kitti'?'':'默认精确匹配。若时钟有抖动，可调整时间容差，1 ms = 1000000 ns。'))
  el('getTemplate').onclick=()=>download('reference.'+({tum:'tum',kitti:'txt'}[kind]||'csv'),rows.join('\n')+'\n')
}
// Keep the active experiment, camera and annotations intact until a candidate
// has passed parsing and evaluation. File reads can finish after cancellation.
const progressDialog=el('importProgress'),importJob=inspectorJob(progressDialog)
let pendingImport=null
function abortImport(){
  if(!pendingImport)return
  const job=pendingImport
  pendingImport=null;importJob.cancel();progressDialog.close()
  job.reject()
}
progressDialog.oncancel=e=>{e.preventDefault();abortImport()}
el('abortImport').onclick=abortImport
async function stageImport(title,prepare,apply,reject){
  abortImport()
  stop();raceStop()
  const job=pendingImport={reject}
  set('importStage',title)
  set('importNote',data||race?'取消后保留当前分析结果。':'仅在本机处理，可随时取消。')
  progressDialog.showModal()
  function finish(answer,error){
    if(job!==pendingImport)return
    pendingImport=null
    progressDialog.close()
    if(error){reject(error);return}
    try{apply(answer)}catch(e){reject(e.message)}
  }
  try{
    const request=await prepare()
    if(job===pendingImport)importJob.run(request,answer=>finish(answer),error=>finish(null,error))
  }catch(e){finish(null,e.message)}
}
async function readTrajectoryFile(file){
  const bytes=await file.arrayBuffer()
  try{return new TextDecoder('utf-8',{fatal:true}).decode(bytes)}
  catch{throw Error(file.name+' 无法按 UTF-8 读取，请转换编码后重新选择。')}
}
function updateReadiness(){
  if(el('startPage').hidden)return
  const multi=task==='multi'
  const ref=el(multi?'raceRef':'reference').files.length,n=el(multi?'raceEst':'estimate').files.length
  const invalid=el('intakeForm').querySelector('input:invalid')
  const ready=!invalid&&ref&&n>=(multi?2:1)&&n<=(multi?4:1)
  el('fileState').classList.toggle('ready',!!ready)
  set('fileState',invalid?'请重新选择':ready?'✓ 已选 '+(ref+n)+' 份':!ref&&!n?'待选文件':
    !ref?'还需参考轨迹':multi?'需 2–4 份估计':'还需估计轨迹')
}
// Translate common input failures at the UI boundary, retaining the parser's
// original line number. Unknown failures still expose the engine's reason.
function intakeMessage(message,multi=false){
  if(!message.startsWith('Failure:'))return message
  const reason=message.replace(/Failure: [^ \n]+ FAILED: /g,'')
  const row=reason.match(/^(reference\.csv|estimate\.csv|estimate-(\d+)):(?:(\d+):)? (.*)$/)
  let source=''
  if(row){
    const file=multi?el(row[2]?'raceEst':'raceRef').files[Number(row[2]||0)]:
      files.get(row[1]==='reference.csv'?'reference':'estimate')
    source=(file?.name||row[1])+(row[3]?' · 第 '+row[3]+' 行':'')+'　'
  }
  const cause=row?.[4]||reason
  const advice=[
    [/bad CSV header/,'CSV 表头应为 t_ns,robot_id,x,y,z，可追加 ,qx,qy,qz,qw。请核对格式选择。'],
    [/non-increasing time/,'同一成员的时间戳必须严格递增，请检查重复或倒序记录。'],
    [/invalid fields/,'请核对所选格式、分隔符和每行的列数。'],
    [/invalid quaternion/,'请检查四元数的顺序和模长。'],
    [/invalid id/,'请检查成员编号是否为空或包含保留字符。'],
    [/^empty$/,'文件中没有可用的轨迹记录。'],
    [/KITTI requires/,'KITTI 按帧号配对，请将两侧格式都设为 KITTI。'],
    [/one robot per file/,'算法对比每份文件只支持一个成员。多机轨迹请使用编队分析。'],
    [/different fleet|missing robot/,'两侧成员编号不一致，请检查参考和估计文件的 robot_id。'],
    [/degenerate common fit|degenerate Sim/,'有效拟合点不足或几何退化，请核对时间容差或改用原始轨迹。'],
    [/empty evaluation|no valid samples/,'评估范围内没有可用样本，请检查时钟、时间单位和配对容差。'],
    [/sample budget exceeded/,'样本数超出浏览器限制，请缩短片段或使用 CLI。']
  ]
  return source+(advice.find(([pattern])=>pattern.test(cause))?.[1]||cause)
}
function showInputError(multi,message){
  const node=el(multi?'raceError':'inputMessage')
  node.textContent=intakeMessage(message,multi)
  node.scrollIntoView({block:'nearest'})
}
function checkIntake(multi){
  const dialog=el(multi?'raceDialog':'inputs')
  if(!validFiles(dialog))return false
  const a=el(multi?'raceRef':'reference'),b=el(multi?'raceEst':'estimate')
  const missing=[!a.files.length&&a,(multi?b.files.length<2||b.files.length>4:!b.files.length)&&b].filter(Boolean)
  for(const input of missing){
    input.parentElement.classList.add('missing')
    input.setAttribute('aria-invalid','true')
  }
  if(!missing.length)return true
  showInputError(multi,multi?'请选择一份参考和 2–4 份估计轨迹。':missing.length===2?'请先选择参考和估计两份轨迹。':
    '还需选择'+missing[0].getAttribute('aria-label')+'。')
  missing[0].focus()
  return false
}
function hideStart(){
  if(el('startPage').hidden)return
  const dialog=el('intakeForm').querySelector('dialog')
  dialog.close();document.querySelector('main').append(dialog)
  document.body.classList.remove('starting')
  el('startPage').hidden=true
}
function showStart(next=task){
  stop();raceStop()
  hideStart()
  task=next
  const multi=task==='multi',dialog=el(multi?'raceDialog':'inputs')
  document.body.classList.add('starting')
  el('startPage').hidden=false
  el('resume').hidden=!data&&!race
  el('intakeForm').append(dialog);dialog.show()
  // Native non-modal dialogs focus the first file input even on first load.
  if(document.readyState==='loading')document.activeElement?.blur()
  else document.querySelector('[data-task='+task+']').focus({preventScroll:true})
  for(const b of document.querySelectorAll('[data-task]'))b.setAttribute('aria-pressed',b.dataset.task===task)
  for(const [i,key] of ['taskTitle','taskHelp','outcome'].entries())set(key,layouts[task][i])
  set('inputMessage','');set('raceError','')
  for(const input of dialog.querySelectorAll('.missing input')){
    input.parentElement.classList.remove('missing')
    input.removeAttribute('aria-invalid')
  }
  if(task==='fleet'&&!files.size){el('format').value='csv';el('estimate_format').value=''}
  set('intakeError','');updateReadiness();formatGuide();window.scrollTo(0,0)
}
function openComparison(item){
  hideStart();race=null
  for(const b of document.querySelectorAll('[data-work]'))b.disabled=!data&&b.dataset.work!=='race'
  if(!data)for(const b of document.querySelectorAll('[data-panel]'))b.disabled=true
  workspaceTab('race',item)
}
for(const b of document.querySelectorAll('[data-task]'))b.onclick=()=>showStart(b.dataset.task)
el('tryCase').onclick=()=>el('examples').click()
el('newTask').onclick=()=>showStart(workspace==='race'?'multi':task)
el('resume').onclick=()=>{hideStart();window.dispatchEvent(new Event('resize'))}
el('resetFiles').onclick=()=>{
  for(const input of el('intakeForm').querySelectorAll('input[type=file]')){input.value='';input.onchange()}
  set('inputMessage','');set('raceError','')
}
for(const id of ['format','raceRefType'])el(id).addEventListener('change',formatGuide)
// Wait for the current file's format detection even on an immediate submit.
const formatReads=new Map()
function detectedFormats(...ids){return Promise.all(ids.map(id=>formatReads.get(id)))}
function inspectFile(id,file){
  formatReads.set(id,detectFormat(id,file))
}
async function detectFormat(id,file){
  if(!file||id==='config'||el('startPage').hidden)return
  const select=el(({reference:'format',estimate:'estimate_format',raceRef:'raceRefType',raceEst:'raceEstType'})[id])
  const prior=select.value
  const text=await file.slice(0,4096).text().catch(()=>'')
  const row=text.split(/\r?\n/).map(s=>s.trim()).find(s=>s&&!s.startsWith('#'))||''
  const kind=row.startsWith('t_ns,robot_id,')?'csv':row.split(',').length===17?'euroc':({8:'tum',12:'kitti'})[row.split(/\s+/).length]
  if(!kind||select.disabled||select.value!==prior||file!==(id.startsWith('race')?el(id).files[0]:files.get(id)))return
  select.value=kind;formatGuide()
}
for(const id of ['raceRef','raceEst']){
  const input=el(id),zone=input.parentElement,caption=zone.querySelector('small'),initial=caption.textContent
  bindFiles(input,file=>{
    caption.textContent=[...input.files].map(f=>f.name).join(' · ')||initial
    set('raceError','');updateReadiness();inspectFile(id,file)
  })
}
for(const id of ['raceRefType','raceEstType','raceDraftFit','raceTol'])el(id).oninput=()=>set('raceError','')
if(location.hash==='#compare')openComparison()
else if(location.hash==='#corridor')run('corridor')
else showStart()
