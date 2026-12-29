// The online replay is opt-in. Opening or dismissing it leaves drafts, loaded
// files, the project library and the active experiment untouched.
;(()=>{
  const lab=el('miluvLab'),board=el('miluvBoard'),seek=el('miluvSeek')
  const chart=el('miluvChart'),map=el('miluvMap'),play=el('miluvPlay')
  const metrics=lab.querySelectorAll('[data-mi-metric]'),members=lab.querySelectorAll('[data-mi-id]')
  const pairs=[[0,1],[0,2],[1,2]]
  const defaults=()=>({index:240,metric:'position',member:1,flat:false,angle:-.26,trails:true,detail:map.clientWidth>=650})
  const pressed=(node,on)=>node.setAttribute('aria-pressed',on)
  const cm=v=>(v*100).toFixed(2)
  const squared=v=>v*v
  const meanSquare=values=>values.reduce((a,b)=>a+squared(b),0)/values.length
  const rms=values=>Math.sqrt(meanSquare(values.flat()))
  let project,result,state,series,max,hit,frameAt,job,animation=0
  function selected(){return state.metric==='position'?[state.member]:pairs[state.member]}
  function stopPreview(){
    cancelAnimationFrame(animation);animation=0
    play.textContent='▶ 播放'
  }
  function renderMap(fraction=0){
    hit=miluvPlot.map(result,state,selected(),fraction,max)
  }
  function render(){
    const i=state.index,t=result.times[i].toFixed(1),[a,b]=series.map(row=>row[i])
    set('miluvTime',t+' s')
    set('miluvA',cm(a));set('miluvB',cm(b))
    for(const [id,v] of [['A',a],['B',b]])el('miluvBar'+id).style.width=(100*v/max)+'%'
    set('miluvDelta',cm(a)===cm(b)?'两组误差相近':'协同定位的误差'+(a>b?'减少 ':'增加 ')+cm(Math.abs(a-b))+' cm')
    el('miluvDelta').classList.toggle('worse',b>a)
    set('miluvClock',t+' / 43.9 s')
    seek.value=i;seek.setAttribute('aria-valuetext',t+' 秒，第 '+(i+1)+' 帧')
    el('miluvPrev').disabled=i===0
    el('miluvNext').disabled=i===result.times.length-1
    renderMap()
    frameAt=miluvPlot.chart(result.times,series,i,max)
  }
  function jump(index){
    stopPreview()
    state.index=Math.max(0,Math.min(result.times.length-1,index))
    render()
  }
  function toggle(){
    if(animation){jump(state.index);return}
    if(state.index===result.times.length-1)jump(0)
    play.textContent='Ⅱ 暂停'
    let last=performance.now(),position=state.index
    function tick(now){
      position+=Math.max(0,now-last)*Number(el('miluvSpeed').value)/100
      last=now
      if(position>=result.times.length-1){jump(result.times.length-1);return}
      // Only interpolate the markers for motion. Numbers stay at measured ticks.
      if(Math.floor(position)!==state.index){state.index=Math.floor(position);render()}
      else renderMap(position-state.index)
      animation=requestAnimationFrame(tick)
    }
    animation=requestAnimationFrame(tick)
  }
  function choose(metric,member){
    stopPreview()
    state.metric=metric;state.member=member
    const position=metric==='position',rows=result[metric]
    set('miluvDetail',position?'偏差图':'实际距离')
    const names=position?['1 号机','2 号机','3 号机']:['1 ↔ 2','1 ↔ 3','2 ↔ 3']
    for(const b of metrics)pressed(b,b.dataset.miMetric===metric)
    members.forEach((b,i)=>{pressed(b,i===member);b.textContent=names[i]})
    const wins=rows[0].filter((r,i)=>meanSquare(rows[1][i])<meanSquare(r)).length
    set('miluvWins','协同定位在 '+wins+' / '+rows[0].length+' 帧的'+(position?'位置':'间距')+'均方误差更小')
    set('miluvNow',names[member]+(position?' · 位置误差':' · 间距误差'))
    set('miluvSeries',names[member]+(position?' · 三维位置误差':' · 绝对间距误差')+'（cm）')
    series=rows.map(run=>run.map(frame=>frame[member]))
    max=Math.ceil(Math.max(...series.flat())*10)/10
    const delta=series[0].map((v,i)=>v-series[1][i])
    for(const [key,label,amount] of [['Best','改善最多',Math.max(...delta)],['Worst','变差最多',Math.min(...delta)]]){
      const i=delta.indexOf(amount),button=el('miluv'+key)
      button.textContent=label+' · '+result.times[i].toFixed(1)+' s'
      button.onclick=()=>jump(i)
    }
    render()
  }
  function view(flat){
    state.flat=flat
    pressed(el('miluvXY'),flat);pressed(el('miluv3D'),!flat)
    if(flat)state.angle=0
    else state.angle=defaults().angle
    set('miluvMapTip',flat?'俯视 XY · 点选飞机':'拖动旋转 · 点选飞机')
    renderMap()
  }
  function populate(){
    for(const key of ['Position','Separation']){
      const [a,b]=result[key.toLowerCase()].map(rms)
      set('miluvPooled'+key,'↓ '+((1-b/a)*100).toFixed(2)+'%')
      set('miluv'+key+'Values',cm(a)+' → '+cm(b))
    }
    state=defaults()
    pressed(el('miluvTrails'),true)
    pressed(el('miluvDetail'),state.detail)
    choose(state.metric,state.member)
    view(false)
  }
  function clearHash(){
    if(location.hash==='#miluv')history.replaceState(history.state,'',location.pathname+location.search)
  }
  function close(){
    job?.abort();stopPreview()
    lab.close();clearHash()
  }
  async function open(){
    if(lab.open)return
    stop();raceStop();gallery.close()
    job?.abort()
    const controller=job=new AbortController()
    board.hidden=true;el('miluvLoading').hidden=false;el('miluvDownload').disabled=true
    set('miluvLoading','正在用 MoonBit 复算两组轨迹…')
    lab.showModal();lab.scrollTop=0
    if(location.hash!=='#miluv')history.replaceState(history.state,'','#miluv')
    try{
      if(!project){
        const {reference,...sample}=JSON.parse(el('miluvSample').textContent)
        for(const run of sample.runs)run.request.reference=reference
        project=sample
      }
      result=await miluvEvaluate(project,controller.signal)
      if(!lab.open||controller.signal.aborted)return
      el('miluvDownload').disabled=false
      el('miluvLoading').hidden=true;board.hidden=false
      populate()
    }catch(e){
      if(controller.signal.aborted)return
      board.hidden=true;el('miluvLoading').hidden=false
      set('miluvLoading','无法复算 MILUV 案例。'+e.message)
    }
  }
  for(const slot of ['start','gallery']){
    const button=el('miluvEntry').content.firstElementChild.cloneNode(true)
    if(slot==='start'){
      button.id='openMiluv'
      document.querySelector('.startHeading').append(button)
    }else{
      button.dataset.case='miluv'
      el('galleryList').before(button)
    }
    button.onclick=open
  }
  el('miluvClose').onclick=close
  lab.oncancel=e=>{e.preventDefault();close()}
  el('miluvDownload').onclick=()=>download('miluv.moonevo.json',JSON.stringify(project,null,2))
  for(const [i,key] of ['A','B'].entries()){
    el('miluvInspect'+key).onclick=()=>{
      if(files.size&&!confirm('复算会替换导入区的文件。继续进入工作台？'))return
      close()
      miluvInspect(project.runs[i],state.index,selected()[0],selected()[1])
    }
  }
  for(const b of metrics)b.onclick=()=>choose(b.dataset.miMetric,state.member)
  members.forEach((b,i)=>b.onclick=()=>choose(state.metric,i))
  el('miluvXY').onclick=()=>view(true)
  el('miluv3D').onclick=el('miluvReset').onclick=()=>view(false)
  el('miluvDetail').onclick=e=>{
    state.detail=!state.detail
    pressed(e.currentTarget,state.detail);renderMap()
  }
  el('miluvTrails').onclick=e=>{
    state.trails=!state.trails
    pressed(e.currentTarget,state.trails);renderMap()
  }
  el('miluvPrev').onclick=()=>jump(state.index-1)
  el('miluvNext').onclick=()=>jump(state.index+1)
  seek.oninput=()=>jump(Number(seek.value))
  seek.onpointerdown=stopPreview
  play.onclick=toggle
  document.addEventListener('visibilitychange',()=>{if(document.hidden&&animation)jump(state.index)})
  lab.onkeydown=e=>{
    if(board.hidden||e.altKey||e.ctrlKey||e.metaKey||e.target.closest('select'))return
    if(e.key===' '&&!e.target.closest('button,a')){
      e.preventDefault()
      if(!e.repeat)toggle()
      return
    }
    if(e.target===seek&&!e.shiftKey)return
    if(e.key==='ArrowLeft'||e.key==='ArrowRight'){
      e.preventDefault();jump(state.index+(e.key==='ArrowLeft'?-1:1)*(e.shiftKey?10:1))
    }
  }
  function scrub(e){jump(frameAt(e.clientX-chart.getBoundingClientRect().left))}
  chart.onpointerdown=e=>{
    if(!e.isPrimary||e.button!==0)return
    chart.setPointerCapture(e.pointerId);scrub(e)
  }
  chart.onpointermove=e=>{if(chart.hasPointerCapture(e.pointerId))scrub(e)}
  let drag
  map.onpointerdown=e=>{
    if(!e.isPrimary||e.button!==0)return
    map.setPointerCapture(e.pointerId)
    drag={angle:state.angle,x:e.clientX,y:e.clientY}
  }
  map.onpointermove=e=>{
    if(!drag||!map.hasPointerCapture(e.pointerId)||state.flat)return
    state.angle=drag.angle+(e.clientX-drag.x)*.009
    renderMap()
  }
  map.onpointerup=e=>{
    if(!drag||!map.hasPointerCapture(e.pointerId))return
    if(Math.hypot(e.clientX-drag.x,e.clientY-drag.y)<6){
      const bounds=map.getBoundingClientRect(),x=e.clientX-bounds.left,y=e.clientY-bounds.top
      const dist=hit.map(p=>Math.min(Math.hypot(x-p.cx,y-p.cy),Math.hypot(x-p.x,y-p.y)))
      if(Math.min(...dist)<26)choose('position',dist.indexOf(Math.min(...dist)))
    }
    drag=null
  }
  map.onpointercancel=()=>{drag=null}
  let compact
  new ResizeObserver(()=>{
    if(!lab.open||board.hidden)return
    const narrow=map.clientWidth<650
    if(compact!==undefined&&compact!==narrow){
      state.detail=!narrow
      pressed(el('miluvDetail'),state.detail)
    }
    compact=narrow
    render()
  }).observe(board)
  function link(){
    if(location.hash==='#miluv')open()
    else if(lab.open)close()
  }
  window.addEventListener('hashchange',link)
  link()
})()
