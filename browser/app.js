'use strict'
const el=id=>document.getElementById(id),set=(id,v)=>el(id).textContent=v
const mint='#48e5cb',gold='#ffbf70',dim='#9cb6d3',statusBar=el('status')
const workerUrl=URL.createObjectURL(new Blob([el('worker').textContent],{type:'text/javascript'}))
const files=new Map(),demos={slam:'回环漂移',timing:'异步变道',corridor:'十机穿越窄道',pair:'双机间距',direction:'等距转向',tetra:'十机编队'}
const datasets={orb:'KITTI 00 · ORB',sptam:'KITTI 00 · S-PTAM',v102:'EuRoC · V1_02'}
if(publicTracks){
  Object.assign(demos,datasets)
  for(const [key,title] of Object.entries(datasets))el('experiment').add(new Option(title,key))
}
el('publicFit').onchange=()=>run(demoName)
let blend=0
let worker,data,frame=0,seconds=[],playing=0,series=[],peak=-1,paths=[]
const robot=el('robot'),metric=el('series'),slider=el('slider'),group=el('group')
const labels={raw:'原始位置',individual:'逐机配准',shared:'共享配准',sim3:'Sim(3) 位置',rotation_deg:'原始旋转',rpe_rotation_deg:'相对旋转 RPE',individual_rotation_deg:'逐机旋转',shared_rotation_deg:'共享旋转',sim3_rotation_deg:'Sim(3) 旋转',rpe:'相对位移',distance_abs:'间距绝对误差',relative_position_m:'机间位置',relative_rotation_deg:'机间旋转',holdout:'仿射留出'}
Object.assign(labels,{actual_volume:'实测体积比',target_volume:'目标体积比',actual_rank:'实测秩',target_rank:'目标秩'})
const unit=key=>/^(actual|target)_/.test(key)?'':key.split(':')[0].endsWith('_deg')?'°':'m'
const fmt=(v,d=3)=>v==null?'—':v.toFixed(d)
function status(text,error=false){statusBar.textContent=text;statusBar.classList.toggle('error',error)}
function stop(){
  cancelAnimationFrame(playing);playing=0;set('play','▶ 播放')
  const snap=blend>0
  blend=0
  if(snap&&data&&(panel==='formation'||panel==='path'))scene()
}
function cancel(){
  resetSlice()
  if(tourState)endTour(false)
  workspaceTab('')
  for(const b of document.querySelectorAll('[data-work]'))b.disabled=true
  el('tour').hidden=true
  el("curveTip").hidden=true;clearEvents();cancelComparison();worker?.terminate();worker=null;stop()
  el('experiment').value=''
  for(const b of document.querySelectorAll('[data-panel]'))b.disabled=true
  el('qualityOpen').disabled=true
  singleInput=null;data=null;slamView=null;camera=null;hits=[];paths=[];series=[];seconds=[]
  el('table').querySelector('tbody').replaceChildren()
  robot.replaceChildren();metric.replaceChildren();group.replaceChildren()
  set('source','')
  el('results').hidden=true;el('start').disabled=false
  el('csv').disabled=el('json').disabled=true
}
function changed(){
  const configured=files.has('config')
  const nearest=el('sync_mode').value==='evo'
  el('interpolate_ns').disabled=nearest
  if(nearest)el('interpolate_ns').value=''
  for(const key of ['format','estimate_format','alignment','offset_ns','tolerance_ns'])el(key).disabled=configured
  set('inputMessage','')
  updateReadiness()
}
for(const id of ['format','estimate_format','alignment','offset_ns','tolerance_ns','rotation','sync_mode','interpolate_ns'])el(id).oninput=changed
// Validate drops before assigning FileList: single-file controls may silently
// keep only the first file. A rejected drop must not submit the old selection.
function bindFiles(input,choose){
  const zone=input.parentElement
  const error=part(zone,'span','')
  error.className='fileError';error.setAttribute('role','alert')
  input.onchange=()=>{
    input.setCustomValidity('');error.textContent=''
    zone.classList.toggle('chosen',!!input.files.length)
    zone.classList.remove('missing')
    input.removeAttribute('aria-invalid')
    choose(input.files[0])
  }
  zone.ondragover=e=>{e.preventDefault();zone.classList.add('over')}
  zone.ondragleave=()=>zone.classList.remove('over')
  zone.ondrop=e=>{
    e.preventDefault();zone.classList.remove('over')
    const dropped=e.dataTransfer.files
    if(input.multiple?dropped.length<2||dropped.length>4:dropped.length!==1){
      // Clear just this draft slot so reselecting the same file fires change.
      input.value='';input.onchange()
      error.textContent=input.multiple?'请一次拖入 2–4 份估计轨迹。':'这里只能放一份文件，请重新选择。'
      input.setCustomValidity(error.textContent)
      updateReadiness()
      return
    }
    input.files=dropped;input.onchange()
  }
}
function validFiles(dialog){
  const invalid=dialog.querySelector('input[type=file]:invalid')
  if(!invalid)return true
  const section=invalid.closest('details')
  if(section)section.open=true
  invalid.focus()
  return false
}
for(const input of document.querySelectorAll('#inputs input[type=file]')){
  const caption=input.parentElement.querySelector('small'),defaultText=caption.textContent
  bindFiles(input,file=>{
    if(file)files.set(input.id,file);else files.delete(input.id)
    changed();inspectFile(input.id,file)
    caption.textContent=file?file.name+' · '+Math.ceil(file.size/1024)+' KiB':defaultText
  })
}
for(const name of ['dragover','drop'])window.addEventListener(name,e=>e.preventDefault())
el('clear').onclick=()=>{
  for(const input of document.querySelectorAll('#inputs input[type=file]')){input.value='';input.onchange()}
  el('offset_ns').value=el('tolerance_ns').value='0'
  el('interpolate_ns').value='';el('format').value='csv';el('estimate_format').value='';el('alignment').value='all';el('rotation').value='';el('sync_mode').value='';el('interpolate_ns').disabled=false
  changed();formatGuide()
}
function computeRun(request,done,fail){
  const current=worker=new Worker(workerUrl)
  function finish(report){
    if(current!==worker)return
    current.terminate();worker=null
    if(report.error)return fail(report.error)
    try{done(report)}catch(e){fail(e.message)}
  }
  current.onerror=e=>finish({error:e.message||'计算线程启动失败，请检查浏览器兼容性。'})
  current.onmessage=e=>finish(e.data)
  current.postMessage(request)
}
async function readLocalInput(request,names){
  await detectedFormats('reference','estimate')
  if(!files.has('reference')||!files.has('estimate'))throw Error('请选择参考和估计两份轨迹。')
  for(const key of projectFields)request[key]=el(key).value.trim()
  for(const [key,file] of [...files]){
    names[key]=file.name
    if(file.size>16*1024*1024)throw Error('文件超过 16 MiB，请截取片段或使用 CLI。')
    request[key]=await readUtf8File(file)
    if(key==='config'&&!request.config.trim())throw Error('配置 JSON 为空，请选择有效文件或清空输入。')
  }
}
function run(demo='',item=null,group=null){
  const retained=demo&&demo===demoName&&annotations.length?{items:exportMarks(),revision:markRevision}:null
  if((demo||item)&&!retained&&!canReplaceMarks()){el('experiment').value=demoName;return}
  const names=item?.names||{},view=item?.view
  const request=item?.request||{threshold_m:String(appliedThreshold),demo:demo==='tetra'?'flight':demo}
  const name=datasets[demo]||(demo?'合成示例 · '+demos[demo]:'本地文件')
  const previous=statusBar.textContent,wasError=statusBar.classList.contains('error')
  set('inputMessage','')
  status('正在计算 · '+name)
  stageImport('正在分析轨迹',async()=>{
    if(demo==='slam')Object.assign(request,{format:'tum',alignment:'sim3',rotation:'yes'})
    if(datasets[demo]){
      Object.assign(request,{demo:'',alignment:el('publicFit').value,rotation:'yes',estimate:publicTracks[demo]},
        demo==='v102'?{reference:publicTracks.euroc,format:'euroc',estimate_format:'tum',sync_mode:'evo',tolerance_ns:'10000000'}
          :{reference:publicTracks.kitti,format:'kitti'})
    }
    if(!demo&&!item)await readLocalInput(request,names)
    return request
  },report=>{
    for(const m of retained?.items||view?.annotations||[])markBounds(m,report.time)
    if(view?.segment_ns)checkProject(view.segment_ns.every(t=>report.time.includes(t)),
      '所选片段的端点不在本次评估时间轴上。')
    if(!demo&&!item&&!canReplaceMarks()){status(previous,wasError);return}
    hideStart()
    el('inputs').close()
    if(item)restoreDraft(item)
    cancel()
    appliedThreshold=report.summary.threshold_m
    demoName=demo;data=report;render()
    singleInput={type:report.ids.length>1?'fleet':'track',names,request}
    el('qualityOpen').disabled=false
    if(retained)restoreMarks(retained.items,retained.revision)
    if(view)restorePlayhead(view)
    if(group){
      const first=snapshotRun(group.first,data)
      clearComparison();pinned=[first,...group.others];changePanel('compare')
    }
    const messages={kitti_nominal_10hz_frame_index:'KITTI 按帧号使用名义 10 Hz',actual_dimension_loss:'实测队形降维',raw_components_in_different_frames:'世界坐标系不同，请核对原始误差',reconstructed_plan_vs_onboard_estimate:'重建目标与机载估计'}
    const warnings=report.summary.warnings.map(w=>messages[w]||(w.startsWith('degenerate:')?'配准退化 '+w.slice(11):w))
    const sync=Object.values(report.summary.sync)
    if(sync.some(s=>s.method==='evo_nearest'))warnings.unshift('evo 近邻，复用 '+sync.reduce((n,s)=>n+(s.reused||0),0)+' 帧')
    const source=demo?name:names.reference+' → '+names.estimate+(names.config?' · '+names.config:'')
    status(source+' · '+report.ids.length+' 台 · '+report.time.length+' 帧 · 计算完成'+
      (warnings.length?' · 提示 '+warnings.slice(0,4).join(' / '):''))
    el('start').disabled=el('csv').disabled=el('json').disabled=false
  },message=>{
    el('experiment').value=demoName
    status(previous,wasError)
    if(demo){
      if(datasets[demoName]&&singleInput)el('publicFit').value=singleInput.request.alignment
      if(!message)return
      if(el('startPage').hidden)status('分析失败 · '+message,true)
      else set('intakeError',message)
    }else if(item)projectMessage(message||'已取消复算。')
    else if(message)showInputError(false,message)
  })
}
el('start').onclick=()=>{if(checkIntake(false))run()}
el('import').onclick=()=>{stop();el('inputs').showModal()}
el('export').onclick=()=>{if(data)el('downloads').showModal();else status('请先完成分析。')}
for(const b of document.querySelectorAll('[data-close]'))b.onclick=()=>b.closest('dialog').close()
el('experiment').onchange=e=>{
  if(e.target.value)run(e.target.value)
  else{el('inputs').showModal();e.target.value=demoName}
}
for(const btn of document.querySelectorAll('[data-demo]'))btn.onclick=()=>run(btn.dataset.demo)
function download(name,text){
  const a=document.createElement('a')
  a.href=URL.createObjectURL(new Blob([text],{type:'application/octet-stream'}))
  a.download=name;a.click();setTimeout(()=>URL.revokeObjectURL(a.href),30000)
}
for(const [id,name] of [['md','report.md'],['tex','metrics.tex'],['eventCsv','events.csv']]){
  el(id).onclick=()=>download(name,data.documents[name])
}
el('svg').onclick=()=>download('overview.svg',data.overview)
el('json').onclick=()=>download('summary.json',JSON.stringify(data.summary,null,2))
el('csv').onclick=()=>download('samples.csv',data.csv)


function render(){
  for(const b of document.querySelectorAll('[data-work]'))b.disabled=false
  frame=0;slider.max=data.time.length-1
  seconds=data.time.map(t=>Number(BigInt(t)-BigInt(data.time[0]))/1e9)
  const {metrics,frames,complete}=data.summary
  el('stats').replaceChildren()
  for(const [name,value] of [['完整帧',complete+' / '+frames],['评估时长',fmt(seconds.at(-1),2)+' s'],
    ['原始 RMSE',fmt(metrics['raw:team']?.rmse)+' m'],['共享 RMSE',fmt(metrics['shared:team']?.rmse)+' m']]){
    const box=document.createElement('div'),caption=document.createElement('small'),b=document.createElement('b')
    box.className='stat';caption.textContent=name;b.textContent=value;box.append(caption,b);el('stats').append(box)
  }
  robot.replaceChildren();metric.replaceChildren();group.replaceChildren()
  robot.add(new Option('全部',''))
  for(const id of data.ids)robot.add(new Option(id,id))
  for(const [type,name] of Object.entries(labels)){
    const keys=[...data.series.keys()].filter(k=>k.startsWith(type+':'))
    if(!keys.length)continue
    group.add(new Option(name,type))
    for(const k of keys)metric.add(new Option(name+' · '+(k.endsWith(':team')?'全队':k.slice(type.length+1).replace('|',' → ')),k))
  }
  metric.value=(metrics['sim3:team']?'sim3:':'raw:')+data.ids[0]
  el('results').hidden=false
  setupPanel();setupSlam();resetView();table();selectSeries();setupEvents()
  el('tour').hidden=demoName!=='corridor'
  el('experiment').hidden=!demoName
}
function table(){
  const body=el('table').querySelector('tbody')
  body.replaceChildren()
  for(const [key,m] of Object.entries(data.summary.metrics)){
    if(!key.startsWith(group.value+':'))continue
    const row=body.insertRow(),cell=row.insertCell(),id=key.slice(group.value.length+1)
    const btn=document.createElement('button')
    btn.textContent=id.replace('|',' → ');btn.disabled=!data.series.has(key)
    btn.onclick=()=>{metric.value=key;metric.onchange()}
    cell.append(btn)
    row.insertCell().textContent=m.valid+' / '+m.total
    for(const k of ['rmse','p95','maximum'])row.insertCell().textContent=m[k]==null?'—':fmt(m[k])+' '+unit(key)
  }
}
group.onchange=table
function fitKind(){
  const mode=metric.value.split(':')[0].replace(/_rotation_deg$/,'')
  return ['sim3','individual','shared'].includes(mode)?mode:''
}
function selectSeries(){
  if(panel==='path'&&viewFit!==fitKind())resetView()
  if(panel==='path'&&slamView)syncSlam()
  const id=metric.value.split(':')[1]
  if(data.ids.includes(id))selected=id
  series=data.series.get(metric.value)
  peak=-1
  for(let i=0;i<series.length;i++)if(series[i]?.value!=null&&(peak<0||series[i].value>series[peak].value+1e-12))peak=i
  el('peak').disabled=peak<0
  const type=metric.value.split(':')[0]
  if(group.value!==type){group.value=type;table()}
  draw()
}
metric.onchange=()=>{
  if(panel==='matrix'){changePanel('path',metric.value);return}
  const id=metric.value.split(':')[1]
  if(robot.value && robot.value!==id){
    robot.value=data.ids.includes(id)?id:''
    resetView()
  }
  selectSeries()
}
el('peak').onclick=()=>seek(peak)
robot.onchange=()=>{
  metric.value='raw:'+(robot.value||data.ids[0])
  resetView();selectSeries()
}

function canvas(id){
  const c=el(id),w=c.clientWidth,h=c.clientHeight
  if(c.width!==w*2||c.height!==h*2){c.width=w*2;c.height=h*2}
  const g=c.getContext('2d');g.setTransform(2,0,0,2,0,0);g.clearRect(0,0,w,h)
  g.textAlign='start';g.textBaseline='alphabetic';g.font='12px Consolas, monospace'
  return [g,w,h]
}
function line(g,points,color,width,dash=[]){
  g.strokeStyle=color;g.lineWidth=width;g.setLineDash(dash);g.beginPath()
  let pen=false
  for(const p of points){
    if(!p){pen=false;continue}
    if(pen)g.lineTo(...p);else g.moveTo(...p)
    pen=true
  }
  g.stroke();g.setLineDash([])
}
function dot(g,x,y,r,color){
  g.fillStyle=color;g.beginPath();g.arc(x,y,r,0,Math.PI*2);g.fill()
}
let yaw,pitch,zoom,center,pathFit,drag=null,viewFit
const map=el('map')
function resetView(){
  perspective=false;following=false;followTrack=null
  viewFit=fitKind()
  if(panel==='path'){
    const label={sim3:'Sim(3) 配准',shared:'共享配准',individual:'逐机配准'}[viewFit]
    const legend=el('legend').lastElementChild
    if(legend)legend.textContent='━ '+(label||'原始估计')
  }
  if(slamView&&panel==='path')syncSlam()
  if(panel==='formation'&&demoName==='corridor'){yaw=.27;pitch=1.19;zoom=1;paths=[];return}
  yaw=panel==='formation'?-.85:-.53;pitch=panel==='formation' ? .56 : .78;zoom=1;paths=[]
  if(['orb','sptam'].includes(demoName)){yaw=0;pitch=0}
  if(demoName==='timing'){yaw=.04;pitch=Math.PI/2;zoom=1}
  const lo=[Infinity,Infinity,Infinity],hi=lo.map(()=>-Infinity)
  for(const id of robot.value?[robot.value]:data.ids){
    for(const side of [0,1]){
      const tf=side&&viewFit&&data.summary.alignment.transforms[viewFit==='individual'?'individual:'+id:viewFit]
      const points=data.tracks[id].map(pair=>{
        const p=pair[side]
        if(!tf||!p)return p
        const s=tf.scale??1
        return tf.r.map((row,j)=>(row.x*p[0]+row.y*p[1]+row.z*p[2])*s+tf.t[['x','y','z'][j]])
      })
      paths.push({id,side,points,tf})
      for(const p of points)if(p)for(let j=0;j<3;j++){
        lo[j]=Math.min(lo[j],p[j]);hi[j]=Math.max(hi[j],p[j])
      }
    }
  }
  center=lo.map((v,j)=>Number.isFinite(v)?(v+hi[j])/2:0)
  fitPathCamera()
  if(panel==='path')pathFit.distance=Math.max(.1,Math.hypot(...hi.map((v,i)=>Number.isFinite(v)?v-lo[i]:0))*2.4)
}
function fitPathCamera(){
  if(panel!=='path')return
  pathFit={distance:pathFit?.distance,...frameTracks(paths.map(t=>t.points),center,yaw,pitch)}
  if(slamView){slamView.angle=[yaw,pitch];slamView.key=null}
}
function scene(){
  if(!data)return
  cameraControls()
  el('bodyAxes').hidden=true
  if(panel==='formation')return formationScene()
  if(panel==='path'&&slamView?.split)return drawSplit()
  const [g,w,h]=canvas('map'),s=pathFit.scale(w-80,h-72)*zoom
  const center=following?followReference()||pathFit.origin:pathFit.origin
  const project=projection(center,w/2,h/2,s,pathFit.distance)
  const focus=robot.value||selected
  const rotation=data.orientations[focus]?.[frame]
  const step=sceneGrid(g,project,center,pathFit.floor,s,pitch)
  g.lineJoin='round'
  const labels=[]
  for(const {id,side,points,tf} of paths){
    const xy=points.map(p=>p&&project(p)),position=displayPoint(points),p=position&&project(position)
    for(let i=0;i<xy.length;i++)if(xy[i]&&!xy[i-1]&&!xy[i+1])dot(g,...xy[i],2,side?mint:gold)
    if(side&&slamView)slamView.xy=xy
    if(side&&slamView?.heat)colorPath(g,xy,(viewFit||'raw')+':'+id)
    else{
      const active=side&&id===focus
      if(active)line(g,xy,mint+'27',7)
      line(g,xy,side?(active?mint:mint+'99'):gold+'bb',active?2.4:1.6,side?[]:[5,5])
      if(active)trailLight(g,[...xy.slice(Math.max(0,frame-25),frame+1),p],mint,4)
    }
    if(!p)continue
    if(side&&id===focus){
      groundShadow(g,project([position[0],position[1],pathFit.floor]),p,mint+'aa')
      dot(g,...p,14,mint+'36')
    }
    dot(g,...p,side?5:7,side?mint:gold)
    if(side&&id===focus&&rotation)axes3D(g,...p,26,rotation,tf)
    if(side&&demoName==='timing'&&sample('raw:A')!=null){
      const target=project(displayPoint(paths.find(t=>t.id===id&&!t.side).points))
      if(Math.hypot(target[0]-p[0],target[1]-p[1])>14){
        line(g,[target,p],coral,2,[4,4])
        g.fillStyle=coral;g.fillText(fmt(sample('raw:A')*100,1)+' cm',p[0]+14,(p[1]+target[1])/2)
      }
    }
    if(side&&(data.ids.length<=4||id===focus||robot.value))labels.push([id,p])
  }
  g.fillStyle='#effbff'
  for(const [id,p] of labels)g.fillText(id,p[0]+9,p[1]-8)
  if(!labels.length)g.fillText('所选成员当前无估计位置',12,23)
  spatialKey(g,w,h,rotation)
  set('scale',(following?'跟随 '+focus+' · ':'')+'网格 '+step.toPrecision(2)+' m · '+zoom.toFixed(1)+'×')
}
map.onpointerdown=e=>{map.setPointerCapture(e.pointerId);drag=[e.clientX,e.clientY,yaw,pitch]}
map.onlostpointercapture=()=>drag=null
map.onpointermove=e=>{
  if(!drag)return
  yaw=drag[2]+(e.clientX-drag[0])*.009
  pitch=Math.min(Math.PI/2,Math.max(-1.57,drag[3]+(e.clientY-drag[1])*.009))
  scene()
}
map.onwheel=e=>{e.preventDefault();zoom=Math.max(.25,Math.min(6,zoom*Math.exp(-e.deltaY*.001)));scene()}
el('reset').onclick=()=>{resetView();scene()}
el('orbit').onclick=()=>{
  singleScene()
  perspective=!perspective
  if(perspective&&(pitch===Math.PI/2||pitch===0)){
    yaw=-.53;pitch=.78;fitPathCamera()
  }
  scene()
}
el('flat').onclick=()=>{perspective=false;yaw=0;pitch=Math.PI/2;if(panel==='path'){zoom=1;fitPathCamera()}scene()}
function draw(){
  if(!data||workspace||panel==='compare'||!el('startPage').hidden)return
  if(panel==='matrix')heatmap();else{scene();insight()}
  if(slamView)drawAxes()
  el('eventCursor').style.left=(seconds[frame]/(seconds.at(-1)||1)*100)+'%'
  if(tourState)updateGuidePrompt()
  slider.value=frame
  const item=series[frame],value=item?.value
  set('time',fmt(seconds[frame])+' s · '+(frame+1)+' / '+seconds.length)
  slider.setAttribute('aria-valuetext',el('time').textContent)
  set('source',data.time[frame]+' ns · '+(item?.reason||'')+' '+(item?.lines||'无对应样本'))
  set('current',value==null?'不可用':panel==='matrix'?fmt(value,2)+(pairType.value==='angle'?'°':' cm'):fmt(value,4)+' '+unit(metric.value))
  plotCurve('curve',sliceRange,frame)
}
function plotCurve(name,range,cursor){
  const [g,w,h]=canvas(name),max=Math.max(.0001,peak<0?0:series[peak].value)
  const x=i=>65+(w-85)*seconds[i]/(seconds.at(-1)||1),y=v=>h-23-v/max*(h-35)
  g.fillStyle=dim
  for(const f of [0,.5,1]){
    line(g,[[65,y(max*f)],[w-20,y(max*f)]],'#395475',1,[3,5])
    g.fillText((max*f).toPrecision(3),6,y(max*f)+3)
  }
  // Shade unavailable intervals, preserving the break in the measured curve.
  for(let i=0;i<series.length;){
    if(series[i]?.value!=null){i++;continue}
    const first=i
    while(i<series.length&&series[i]?.value==null)i++
    const left=x(first),right=x(Math.min(i,series.length-1))
    g.fillStyle='#bd9aff2b';g.fillRect(left,6,Math.max(2,right-left),h-24)
    if(right-left>30){g.fillStyle=lilac;g.fillText('无值',left+2,20)}
  }
  const points=series.map((row,i)=>row?.value==null?null:[x(i),y(row.value)])
  for(let i=0;i<points.length;i++)if(points[i]&&!points[i-1]&&!points[i+1])dot(g,...points[i],2,mint)
  const fill=g.createLinearGradient(0,0,0,h-20)
  fill.addColorStop(0,'#48e5cb55');fill.addColorStop(1,'#48e5cb03')
  g.fillStyle=fill
  for(let i=0;i<points.length;i++){
    if(!points[i])continue
    g.beginPath();g.moveTo(points[i][0],h-23)
    while(points[i])g.lineTo(...points[i++])
    g.lineTo(points[i-1][0],h-23);g.closePath();g.fill()
  }
  line(g,points,mint,2)
  if(range){
    const a=x(range.lo),b=x(range.hi)
    g.fillStyle='#56dbff21';g.fillRect(a,5,Math.max(2,b-a),h-26)
    for(const pos of [a,b]){
      line(g,[[pos,6],[pos,h-21]],gold,1.5)
      g.fillStyle=gold;g.fillRect(pos-3,4,6,6)
    }
  }
  if(cursor!=null){
    line(g,[[x(cursor),6],[x(cursor),h-18]],'white',1)
    const value=series[cursor]?.value
    if(value!=null)dot(g,x(cursor),y(value),4,'white')
  }
  g.fillStyle=dim;g.fillText('0 s',65,h-5);g.textAlign='right';g.fillText(fmt(seconds.at(-1))+' s',w-20,h-5)
}
function seek(i){stop();frame=i;draw()}
slider.oninput=()=>seek(Number(slider.value))
function curveIndex(e){
  const t=(e.offsetX-65)/(e.target.clientWidth-85)*seconds.at(-1)
  return seconds.reduce((j,v,i)=>Math.abs(v-t)<Math.abs(seconds[j]-t)?i:j,0)
}
const tip=el('curveTip')
function curveHover(e){
  if(e.pointerType==='touch'||!data)return
  const i=curveIndex(e),v=series[i]?.value
  const suffix=panel==='matrix'?(pairType.value==='angle'?'°':' cm'):unit(metric.value)
  tip.textContent=fmt(seconds[i],3)+' s  ·  '+(v==null?'无值':fmt(v,4)+suffix)
  tip.hidden=false
  tip.style.left=Math.max(4,Math.min(innerWidth-tip.offsetWidth-5,e.clientX-tip.offsetWidth/2))+'px'
  tip.style.top=Math.max(4,e.clientY-46)+'px'
}
window.addEventListener('scroll',()=>{tip.hidden=true})
el('play').onclick=()=>{
  if(playing)return stop()
  if(frame===seconds.length-1)seek(0)
  // Pause on crossing the peak, including after a manual pause or rewind.
  const pauseAt=tourState?.step===1&&frame<tourState.peak?tourState.peak:null
  playUntil(pauseAt??seconds.length-1)
}
function playUntil(endFrame){
  // Integrate each interval once so a rate change preserves the playhead.
  let time=seconds[frame],previous=performance.now()
  function tick(now){
    const last=frame
    if(now>previous){
      time+=(now-previous)*Number(el('rate').value)/1000
      previous=now
    }
    while(frame<endFrame&&seconds[frame+1]<=time)frame++
    if(frame>=endFrame){
      seek(endFrame)
      return
    }
    const span=seconds[frame+1]-seconds[frame]
    // Only interpolate the display between adjacent high-rate observations.
    blend=(panel==='formation'||(panel==='path'&&following&&!slamView?.split))&&span>0&&span<=.100000001?Math.max(0,(time-seconds[frame])/span):0
    if(frame!==last)draw()
    else if(blend)scene()
    playing=requestAnimationFrame(tick)
  }
  set('play','暂停');playing=requestAnimationFrame(tick)
}
new ResizeObserver(draw).observe(map)
