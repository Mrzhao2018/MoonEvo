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
  set('formatTips',tips[kind]+' 每份 ≤ 16 MiB。'+(kind==='kitti'?'':'默认精确匹配。若时钟有抖动，可调整时间容差，1 ms = 1000000 ns。'))
  el('getTemplate').onclick=()=>download('reference.'+({tum:'tum',kitti:'txt'}[kind]||'csv'),rows.join('\n')+'\n')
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
  for(const b of document.querySelectorAll('[data-task]'))b.setAttribute('aria-pressed',b.dataset.task===task)
  for(const [i,key] of ['taskTitle','taskHelp','outcome'].entries())set(key,layouts[task][i])
  set('inputMessage','');set('raceError','')
  if(task==='fleet'&&!files.size){el('format').value='csv';el('estimate_format').value=''}
  formatGuide();window.scrollTo(0,0)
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
async function inspectFile(id,file){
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
  input.onchange=()=>{
    zone.classList.toggle('chosen',!!input.files.length)
    caption.textContent=[...input.files].map(f=>f.name).join(' · ')||initial
    inspectFile(id,input.files[0])
  }
  zone.ondrop=e=>{e.preventDefault();input.files=e.dataTransfer.files;input.onchange()}
}
if(location.hash==='#compare')openComparison()
else if(location.hash==='#corridor')run('corridor')
else showStart()
