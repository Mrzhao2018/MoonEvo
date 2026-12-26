// Auxiliary workspaces keep the original experiment and playhead intact.
let workspace=''
function workspaceTab(name,item){
  stop()
  if(name==='paper'&&workspace!=='paper')el('paperSource').value=workspace==='race'&&race?'race':'single'
  if(workspace==='race')leaveRace()
  document.body.classList.remove('raceReport')
  workspace=name
  document.body.classList.toggle('racing',name==='race')
  for(const id of ['overview','paper','race'])el(id).hidden=id!==name
  el('results').hidden=!!name||!data
  el('tour').hidden=!!name||demoName!=='corridor'||!data
  for(const b of document.querySelectorAll('[data-work]'))b.setAttribute('aria-pressed',b.dataset.work===name)
  for(const b of document.querySelectorAll('[data-panel]'))b.setAttribute('aria-pressed',!name&&b.dataset.panel===panel)
  if(name==='race')enterRace(item)
  if(name==='overview')overview()
  if(name==='paper')reportView()
}
for(const b of document.querySelectorAll('[data-work]'))b.onclick=()=>{
  if(b.dataset.work==='race'&&!race&&!demoName)return showStart('multi')
  if(data||race)workspaceTab(b.dataset.work)
}
function overview(){
  const {frames,complete,metrics,events}=data.summary
  set('ovTitle',demos[demoName]||'本地轨迹')
  set('ovMeta',data.ids.length+' 台机器人　 /　'+frames.toLocaleString()+' 帧　 /　'+fmt(seconds.at(-1),2)+' s')
  const pct=100*complete/frames
  el('ovRate').style.setProperty('--fill',pct+'%')
  set('ovRate',fmt(pct,1)+'%')
  set('ovRaw',fmt(metrics['raw:team']?.rmse,4)+' m')
  set('ovBreaks',events.filter(a=>a.kind==='missing').length)
  set('ovAlerts',events.filter(a=>a.kind==='tracking').length)
  set('ovLimit','阈值 '+data.summary.threshold_m+' m')
  const holder=el('profiles')
  holder.replaceChildren()
  const tracks=data.ids.map(id=>{
    const key='raw:'+id
    const values=data.series.get(key).map(x=>x?.value??null)
    const peak=metrics[key].maximum
    return {id,values,peak,idx:peak==null?-1:values.indexOf(peak)}
  })
  const top=Math.max(.00001,...tracks.map(x=>x.peak||0))
  for(const {id,values,peak,idx} of tracks){
    const row=part(holder,'button','')
    row.className='profile'
    part(row,'b',id)
    const plot=part(row,'canvas','')
    part(row,'span',peak==null?'—':fmt(peak,4)+' m  ›')
    row.disabled=idx<0
    row.onclick=()=>{
      changePanel('path','raw:'+id)
      robot.value=id;resetView();seek(idx)
    }
    plot.width=1400;plot.height=70
    const g=plot.getContext('2d')
    const pts=values.map((v,i)=>v==null?null:[6+i*1388/Math.max(1,frames-1),63-55*v/top])
    line(g,pts,peak===top?'#ff8397':mint,4)
    if(idx>=0)dot(g,...pts[idx],6,gold)
  }
}
el('paperSource').onchange=reportView
function reportView(){
  const src=el('paperSource')
  src.options[0].disabled=!data
  src.options[1].disabled=!race
  if(!race)src.value='single'
  document.body.classList.toggle('raceReport',src.value==='race')
  set('reportTitle',demos[demoName]||'本地轨迹')
  set('paperText',data?.documents['report.md']||'')
  const holder=el('paperFiles')
  holder.replaceChildren()
  if(src.value==='race'){comparisonReport(holder);paperPreview();return}
  paperPreview()
  for(const id of ['md','tex','svg','eventCsv','json','csv']){
    part(holder,'button',el(id).textContent).onclick=()=>el(id).click()
  }
}

// Use the same keys in both players without taking native keys from forms,
// buttons, dialogs, or charts in other workspaces.
function keyGuide(){
  stop();raceStop();el('keyGuide').showModal()
}
for(const b of document.querySelectorAll('.keyHelp'))b.onclick=keyGuide
document.addEventListener('keydown',e=>{
  if(e.defaultPrevented||e.isComposing||e.ctrlKey||e.metaKey||e.altKey||
     document.querySelector('dialog[open]')||e.target.isContentEditable)return
  const multi=workspace==='race'
  const axis=multi?el('raceSeek'):slider
  if(!axis.clientWidth||(multi?!race:!data))return
  if(e.target!==axis&&e.target.closest('input,select,textarea,button,a,summary'))return
  const index=multi?race.i:frame,n=multi?race.n:seconds.length
  const step=e.shiftKey?10:1
  if(e.key===' '||e.key==='?'){
    e.preventDefault()
    if(!e.repeat){
      if(e.key==='?')keyGuide()
      else el(multi?'racePlay':'play').click()
    }
    return
  }
  const move={ArrowLeft:index-step,ArrowRight:index+step,Home:0,End:n-1}
  if(!Object.hasOwn(move,e.key))return
  e.preventDefault()
  const next=Math.min(n-1,Math.max(0,move[e.key]))
  if(multi)raceJump(next)
  else seek(next)
})
