// The lab owns its workers, downloads and playhead. Only an explicit handoff
// may replace the active Studio experiment.
const miluvAtlas=JSON.parse(el('miluvAtlas').textContent)
;(()=>{
  const lab=el('miluvLab'),board=el('miluvBoard'),seek=el('miluvSeek')
  const chart=el('miluvChart'),map=el('miluvMap'),play=el('miluvPlay'),catalog=el('miluvCatalog')
  const notice=el('miluvGapNotice'),pauseGaps=el('miluvPauseGaps')
  const metrics=lab.querySelectorAll('[data-mi-metric]'),members=lab.querySelectorAll('[data-mi-id]')
  const flags=lab.querySelectorAll('[data-flag]'),flights=miluvAtlas.index
  const pairs=[[0,1],[0,2],[1,2]],cache=new Map()
  const stories=['#miluv?time=29.0&id=2&metric=separation',
    '#miluv/noAprilTags_3_random3_2b?time=185.0&id=3',
    '#miluv/noAprilTags_3_random3_2b?time=57.0&id=2',
    '#miluv/default_3_zigzag_2?time=49.7&id=3']
  const camera=()=>({flat:false,angle:-.26,pitch:.62,zoom:1,panX:0,panY:0})
  const pressed=(node,on)=>node.setAttribute('aria-pressed',on)
  const cm=v=>(v*100).toFixed(2)
  const clamp=(x,a,b)=>Math.max(a,Math.min(b,x))
  const time=i=>rows[i*3][0]
  const shortName=f=>f.replace('default_3_','').replace('noAprilTags_3_','无标签板 · ').replace('cirObstacles_3_','CIR 遮挡 · ').replace('cir_3_','CIR · ')
    .replace('movingTriangle','移动三角形').replace('zigzag','折线飞行').replace('random','随机运动 ').replace('_',' · 布局 ')
  let project,result,review,rows,state,series,max,limit,hit,frameAt,job,animation=0
  let cursor=0,flight,focus=false,windowStart=0,observation=false
  let recent=null
  function selected(){return state.metric==='position'?[state.member]:pairs[state.member]}
  function stopPreview(){
    cancelAnimationFrame(animation);animation=0
    play.textContent='▶ 播放'
  }
  function clearGap(){
    recent=null
    notice.hidden=true
  }
  // Inspect the whole interval traversed since the previous paint. At 2×
  // a single missing sample lasts only 50 ms and may never be painted.
  const noticeMs=4500
  function remember(gap,now){
    // Bundle closely spaced interruptions without sending a click back
    // to a much earlier part of the flight during sustained dropouts.
    if(!recent||now-recent.since>=noticeMs)recent={start:gap.start,since:now,count:0,flags:0}
    recent.last=gap
    recent.count++
    recent.flags|=gap.flags
    recent.holding=null
  }
  function gapNotice(now){
    if(!recent)return
    const {start,last,flags,count}=recent
    const inGap=cursor<=last.end
    if(inGap===recent.holding){
      if(!inGap&&now>=recent.until&&!notice.matches(':hover,:focus-within'))clearGap()
      return
    }
    recent.holding=inGap
    if(!inGap)recent.until=now+noticeMs
    const causes=[]
    if(flags&1)causes.push('测距不足')
    if(flags&16)causes.push('测高异常')
    if(flags&32)causes.push('动捕缺失')
    const label=count===1?(last.end-start+1)+' 帧未评分':count+' 段缺口'
    set('miluvGapType',time(start).toFixed(1)+' s'+(count>1?' 起':'')+' · '+causes.join('、'))
    set('miluvGapInfo',label+' · '+(inGap?'画面定格于 '+time(last.start-1).toFixed(1)+' s':'已恢复'))
    notice.hidden=false
  }
  el('miluvGapReview').onclick=()=>{
    if(recent){observation=false;jump(recent.start);play.focus({preventScroll:true})}
  }
  function renderMap(fraction=0){
    if(!result||observation)return
    const i=state.index
    if(i<0){
      // Only the picture holds. The actual cursor, error readouts, export
      // and timeline retain the missing sample, with no synthetic position.
      hit=null
      if(recent)miluvPlot.map(result,{...state,index:review.axis[recent.last.start-1]},selected(),0,max)
      return
    }
    const next=review.axis[cursor+1]
    hit=miluvPlot.map(result,state,selected(),next===i+1?fraction:0,max)
  }
  const eventLabels=['单侧','几何弱','测高','退步','缺口']
  function eventRows(){return review.events[selected()[0]]}
  function drawTimeline(){
    const end=review.axis.length-1
    if(!focus)windowStart=0
    else if(cursor<windowStart||cursor>windowStart+100)centerRange()
    const extent=[windowStart,focus?Math.min(end,windowStart+100):end]
    const ceiling=series?(focus?max:limit):5
    set('miluvRangeHint',max>ceiling?'超出 '+Math.round(ceiling*100)+' cm 标顶 · 局部查看全值':'点击标记跳转')
    frameAt=miluvTimeline(chart,rows,review.axis,series,eventRows(),cursor,extent,ceiling,selected()[0])
  }
  function centerRange(){
    windowStart=clamp(cursor-50,0,Math.max(0,review.axis.length-101))
  }
  function support(f){
    const labels=[]
    if(f&64)labels.push('锚点不足')
    else if(f&1)labels.push('同伴锚点不足')
    if(f&2)labels.push('单侧测距')
    if(f&4)labels.push('几何弱')
    if(f&8)labels.push('测高异常')
    else if(f&16)labels.push('同伴测高异常')
    if(f&32)labels.push('动捕缺口')
    return labels.join(' · ')||'未触发预警'
  }
  function readings(j){
    const row=rows[3*cursor+j],g=row[5],f=row[7]
    set('miluvRiskName',(j+1)+' 号机 · 观测窗口 ↗')
    set('miluvRiskLabel',support(f))
    el('miluvRiskLabel').classList.toggle('warn',!!f)
    set('miluvCount',row[2]+' 条')
    set('miluvGeometry',g===null?'—':g>0&&g<.001?g.toExponential(2):g.toFixed(3))
    set('miluvHeight',row[6].toFixed(2)+' m')
    const invalid=state.index<0,show=observation||(invalid&&!recent)
    el('miluvObservation').hidden=!show
    for(const c of lab.querySelectorAll('.miMapFoot,.miMapTools,.miZoom'))c.inert=show
    el('miluvRisk').ariaDisabled=String(invalid&&show)
    el('miluvReturn').hidden=invalid
    el('miluvNearest').hidden=!invalid||!result
    if(!show)return
    set('miluvReason',!invalid?'锚点测距窗口':f&1?'三机测距支持不足':f&32?'动捕参考缺失':'测高异常')
    const spike=rows.slice(3*cursor,3*cursor+3).find(r=>r[7]&8)
    const info=spike?spike[1]+' 号机测高峰值 '+spike[6].toFixed(2)+' m，超过室内阈值。':''
    set('miluvReasonText',invalid?info+'此帧未评分。':'横条跨过中线时，目标时刻前后均有锚点测距。')
    for(let i=0;i<3;i++){
      const [,,n,first,last]=rows[3*cursor+i],line=el('miluvSpans').children[i]
      const interval=n?Math.round(first)+' 至 '+Math.round(last)+' ms':'无测距'
      line.lastElementChild.textContent=n+' 条'
      line.title=interval
      const span=line.querySelector('i')
      span.style.left=(500+first)/10+'%'
      span.style.width=(last-first)/10+'%'
      span.hidden=!n
      line.querySelector('small').textContent=interval
      line.classList.toggle('warn',!!(rows[3*cursor+i][7]&(2|4|8|64)))
    }
  }
  function render(fraction=0){
    const i=state.index=review.axis[cursor],t=time(cursor).toFixed(1)
    const valid=i>=0
    set('miluvTime',t+' s')
    set('miluvClock',t+' / '+time(review.axis.length-1).toFixed(1)+' s')
    seek.value=cursor;seek.setAttribute('aria-valuetext',t+' 秒，第 '+(cursor+1)+' 帧')
    el('miluvPrev').disabled=cursor===0
    el('miluvNext').disabled=cursor===review.axis.length-1
    for(const [m,id] of ['A','B'].entries()){
      set('miluv'+id,valid?cm(series[m][i]):'—')
      el('miluvBar'+id).style.width=valid?100*series[m][i]/max+'%':'0%'
      el('miluvInspect'+id).disabled=!valid
    }
    const gain=valid?series[0][i]-series[1][i]:0
    set('miluvDelta',!valid?'此帧未评分':Math.abs(gain)<.00005?'两组误差相近':'协同误差'+(gain>0?'减少 ':'增加 ')+cm(Math.abs(gain))+' cm')
    el('miluvDelta').classList.toggle('worse',gain<0)
    el('miluvDelta').classList.toggle('unscored',!valid)
    readings(selected()[0]);renderMap(fraction);drawTimeline()
  }
  function jump(index){
    stopPreview();clearGap()
    cursor=clamp(index,0,review.axis.length-1)
    render()
  }
  function pause(){
    stopPreview()
    if(review.axis[cursor]<0)clearGap()
    render()
  }
  function toggle(){
    if(animation){pause();return}
    if(cursor===review.axis.length-1)jump(0)
    play.textContent='Ⅱ 暂停'
    let last=performance.now(),position=cursor
    // A manual seek, a deep link or an auto-pause may start inside a gap.
    // Keep moving through that segment instead of stopping at it again.
    const gaps=result?review.gaps:[]
    let next=0
    while(next<gaps.length&&gaps[next].start<=cursor){
      const gap=gaps[next++]
      if(!observation&&gap.start>0&&gap.end>=cursor){
        remember(gap,last);gapNotice(last);render()
      }
    }
    function tick(now){
      position+=Math.max(0,now-last)*Number(el('miluvSpeed').value)/100
      last=now
      const end=review.axis.length-1,frame=Math.min(end,Math.floor(position))
      while(next<gaps.length&&gaps[next].start<=frame){
        const gap=gaps[next++]
        if(pauseGaps.checked){jump(gap.start);return}
        if(!observation)remember(gap,now)
      }
      if(frame===end){cursor=end;pause();gapNotice(now);return}
      if(frame!==cursor){cursor=frame;render(position-frame)}
      else if(state.index>=0)renderMap(position-frame)
      gapNotice(now)
      animation=requestAnimationFrame(tick)
    }
    animation=requestAnimationFrame(tick)
  }
  function choose(metric,member){
    stopPreview();clearGap()
    state.metric=metric;state.member=member
    const position=metric==='position',stats=review[metric]
    set('miluvDetail',position?'偏差图':'实际距离')
    const names=position?['1 号机','2 号机','3 号机']:['1 ↔ 2','1 ↔ 3','2 ↔ 3']
    for(const b of metrics){pressed(b,b.dataset.miMetric===metric);b.disabled=!result}
    members.forEach((b,i)=>{pressed(b,i===member);b.textContent=names[i]})
    set('miluvWins',stats?'协同定位在 '+stats.wins+' / '+result.times.length+' 帧的'+(position?'位置':'间距')+'均方误差更小':'没有可同时定位三机的 1 秒窗口。')
    set('miluvNow',names[member]+(position?' · 位置误差':' · 间距误差'))
    set('miluvSeries',!stats?names[member]+' · 每窗锚点测距数（至少 5 条）':names[member]+(position?' · 三维位置误差':' · 绝对间距误差')+'（cm）')
    series=stats?result[metric].map(run=>run.map(frame=>frame[member])):null
    const values=series?series.flat().sort((a,b)=>a-b):[1]
    max=Math.max(.1,Math.ceil(values.at(-1)*10)/10)
    // Keep rare multi-metre outliers from flattening the normal centimetre range.
    limit=Math.min(max,Math.max(.5,Math.ceil(values[Math.floor(.99*values.length)]*15)/10))
    if(max<limit*1.5)limit=max
    for(const [key,label] of [['Best','改善最多'],['Worst','变差最多']]){
      const button=el('miluv'+key)
      button.hidden=!stats
      if(!stats)continue
      const i=stats[key.toLowerCase()][member]
      button.textContent=label+' · '+time(i).toFixed(1)+' s'
      button.onclick=()=>jump(i)
    }
    const j=selected()[0],ev=eventRows()
    set('miluvFlagTitle',(j+1)+' 号机')
    flags.forEach((b,k)=>{
      b.textContent=eventLabels[k]+' '+ev[k].length
      b.disabled=!ev[k].length
    })
    set('miluvFinding',stats?(j+1)+' 号机 · '+ev[3].length+' 帧退步，'+review.hit[j]+' 帧有预警':'本场仅展示观测')
    set('miluvEvidence',stats?'有效帧中，'+review.triggered[j]+' 帧触发本机单侧测距或几何预警，其中 '+review.improved[j]+' 帧协同更准。若预警时切回独立定位，本机位置 RMSE 从 '+cm(review.cooperative[j])+' 变为 '+cm(review.fallback[j])+' cm。此模拟不改变原始结果。':'测距支持不足，无法计算位置误差。')
    render()
  }
  function view(flat){
    Object.assign(state,camera(),{flat,angle:flat?0:camera().angle})
    pressed(el('miluvXY'),flat);pressed(el('miluv3D'),!flat)
    set('miluvMapTip',flat?'俯视 · 拖动平移':'拖动旋转 · 滚轮缩放 · Shift 平移')
    renderMap()
  }
  function populate(entry,params){
    const raw=Number(params.get('time'))
    const metric=result&&params.get('metric')==='separation'?'separation':'position'
    const member=['1','2','3'].indexOf(params.get('id'))
    const initial=member<0?(entry?0:1):member
    const fallback=entry?review[metric]?.best[initial]??0:240
    cursor=params.has('time')&&Number.isFinite(raw)?clamp(Math.round((raw-time(0))*10),0,review.axis.length-1):fallback
    state={...camera(),index:review.axis[cursor],trails:true,detail:map.clientWidth>=650,anchors:false,layers:[true,true,true]}
    focus=observation=false
    el('miluvGapControls').hidden=!result||!review.gaps.length
    set('miluvGapSummary','本场有 '+review.gaps.length+' 段未评分')
    seek.max=review.axis.length-1
    for(const key of ['Position','Separation']){
      const stats=review[key.toLowerCase()]
      set('miluvPooled'+key,stats?'↓ '+stats.gain.toFixed(2)+'%':'—')
      set('miluv'+key+'Values',stats?stats.rmse.map(cm).join(' → '):'测距不足')
    }
    for(const key of ['Trails','LayerA','LayerB'])pressed(el('miluv'+key),true)
    for(const key of ['Range','Anchors'])pressed(el('miluv'+key),false)
    pressed(el('miluvDetail'),state.detail)
    lab.querySelectorAll('[data-story]').forEach((b,i)=>pressed(b,stories[i]===location.hash))
    el('miluvAudit').open=false
    set('miluvFlight',entry?.flight??'default_3_random_0 · 16–44 s')
    set('miluvMeta',(entry?entry.flight:'内嵌示例')+' · '+time(0).toFixed(1)+'–'+time(review.axis.length-1).toFixed(1)+' s · '+(result?.times.length||0)+'/'+review.axis.length+' 帧有效')
    el('miluvDownload').disabled=!project
    el('miluvShare').disabled=false
    choose(metric,initial)
    view(false)
  }
  function close(){
    job?.abort();stopPreview()
    catalog.close();lab.close()
    if(/^#miluv(?:[/?]|$)/.test(location.hash))history.replaceState(history.state,'',location.pathname+location.search)
  }
  async function open(){
    const [route,search]=location.hash.split('?')
    const name=route.slice(7),entry=flights.find(f=>f.flight===name)
    if(!lab.open){stop();raceStop();gallery.close();lab.showModal()}
    catalog.close()
    job?.abort();stopPreview()
    const controller=job=new AbortController()
    board.hidden=true;el('miluvLoading').hidden=false
    el('miluvRetry').hidden=el('miluvBack').hidden=true
    el('miluvDownload').disabled=el('miluvShare').disabled=true
    set('miluvName',entry?shortName(name):'三机实飞 · 精选片段')
    set('miluvMeta','')
    set('miluvMessage',entry?'正在加载本场数据并用 MoonBit 核对观测…':'正在用 MoonBit 复算两组轨迹…')
    lab.scrollTop=0
    try{
      if(name&&!entry)throw Error('没有找到这次飞行，请重新选择。')
      const data=cache.get(name)??await miluvLoad(entry,controller.signal)
      if(!lab.open||controller.signal.aborted)return
      cache.delete(name);cache.set(name,data)
      if(cache.size>3)cache.delete(cache.keys().next().value)
      ;({project,result,review,rows}=data)
      flight=name
      board.dataset.flight=name||'quick'
      el('miluvLoading').hidden=true;board.hidden=false
      populate(entry,new URLSearchParams(search))
    }catch(e){
      if(controller.signal.aborted)return
      cache.delete(name);board.hidden=true;el('miluvLoading').hidden=false
      el('miluvRetry').hidden=false;el('miluvBack').hidden=!name
      set('miluvMessage','无法打开本场飞行。'+e.message)
    }
  }
  function go(hash){
    if(hash!==location.hash)history.replaceState(history.state,'',hash)
    open()
  }
  for(const slot of ['start','gallery']){
    const button=el('miluvEntry').content.firstElementChild.cloneNode(true)
    if(slot==='start'){
      button.id='openMiluv'
      document.querySelector('.startHeading').append(button)
    }else{
      button.dataset.case='miluv';el('galleryList').before(button)
    }
    button.onclick=()=>go('#miluv')
  }
  for(const f of flights){
    const b=document.createElement('button')
    b.dataset.flight=f.flight
    const title=document.createElement('span')
    title.textContent=shortName(f.flight)
    const note=document.createElement('small')
    const code=document.createElement('span')
    code.textContent=f.flight+' · '
    note.append(code,Math.ceil(f.bytes/1024)+' KB')
    title.append(note);b.append(title)
    for(const [i,gain] of [null,f.position,f.separation].entries()){
      const value=document.createElement('span')
      value.textContent=i===0?f.valid+' / '+f.air_ticks:gain==null?(i===2?'仅观测':'—'):gain.toFixed(1)+'%'
      value.style.setProperty('--gain',gain+'%');b.append(value)
    }
    if(!f.valid)b.className='miSparse'
    b.onclick=()=>go('#miluv/'+f.flight)
    el('miluvList').append(b)
  }
  el('miluvBrowse').onclick=()=>{
    catalog.querySelectorAll('[data-flight]').forEach(b=>pressed(b,b.dataset.flight===(board.dataset.flight||'quick')))
    catalog.showModal()
  }
  el('miluvRetry').onclick=open
  el('miluvDismiss').onclick=()=>catalog.close()
  el('miluvQuick').onclick=el('miluvBack').onclick=()=>go('#miluv')
  lab.querySelectorAll('[data-story]').forEach((b,i)=>b.onclick=()=>go(stories[i]))
  el('miluvClose').onclick=close
  lab.oncancel=e=>{if(e.target===lab){e.preventDefault();close()}}
  el('miluvDownload').onclick=()=>download((flight||'miluv')+'.moonevo.json',JSON.stringify(project,null,2))
  el('miluvShare').onclick=async()=>{
    const url=new URL(location.href)
    url.hash='miluv'+(flight?'/'+flight:'')+'?time='+time(cursor).toFixed(1)+'&id='+(state.member+1)+'&metric='+state.metric
    try{
      await navigator.clipboard.writeText(url.href);set('miluvShare','已复制 ✓')
      setTimeout(()=>set('miluvShare','复制此帧链接'),1800)
    }catch{prompt('复制当前帧链接',url.href)}
  }
  for(const [i,key] of ['A','B'].entries()){
    el('miluvInspect'+key).onclick=()=>{
      if(files.size&&!confirm('复算会替换导入区的文件。继续进入工作台？'))return
      close()
      miluvInspect(project.runs[i],state.index,selected()[0],selected()[1])
    }
    el('miluvLayer'+key).onclick=e=>{
      state.layers[i+1]=!state.layers[i+1]
      pressed(e.currentTarget,state.layers[i+1]);renderMap()
    }
  }
  for(const b of metrics)b.onclick=()=>choose(b.dataset.miMetric,state.member)
  members.forEach((b,i)=>b.onclick=()=>choose(state.metric,i))
  flags.forEach((b,k)=>b.onclick=()=>{
    const indices=eventRows()[k]
    const next=indices.find((i,j)=>i>cursor&&(!j||i>indices[j-1]+1))??indices[0]
    if(k===3&&state.metric!=='position')choose('position',selected()[0])
    observation=false;jump(next)
  })
  el('miluvRange').onclick=e=>{
    focus=!focus;pressed(e.currentTarget,focus)
    centerRange();drawTimeline()
  }
  el('miluvRisk').onclick=el('miluvReturn').onclick=()=>{observation=!observation&&state.index>=0;jump(cursor)}
  el('miluvNearest').onclick=()=>{
    const k=review.axis.reduce((best,id,i)=>id>=0&&Math.abs(cursor-i)<Math.abs(cursor-best)?i:best,Infinity)
    observation=false;jump(k)
  }
  el('miluvXY').onclick=()=>view(true)
  el('miluv3D').onclick=el('miluvReset').onclick=()=>view(false)
  for(const key of ['Detail','Trails','Anchors']){
    const field=key.toLowerCase()
    el('miluv'+key).onclick=e=>{
      state[field]=!state[field];pressed(e.currentTarget,state[field]);renderMap()
    }
  }
  el('miluvPrev').onclick=()=>jump(cursor-1)
  el('miluvNext').onclick=()=>jump(cursor+1)
  seek.oninput=()=>jump(Number(seek.value))
  seek.onpointerdown=pause
  play.onclick=toggle
  document.addEventListener('visibilitychange',()=>{if(document.hidden&&animation)pause()})
  lab.onkeydown=e=>{
    if(catalog.open||board.hidden||e.altKey||e.ctrlKey||e.metaKey||e.target===pauseGaps||e.target.closest('select'))return
    if(e.key===' '&&!e.target.closest('button,a,summary')){
      e.preventDefault();if(!e.repeat)toggle();return
    }
    if(e.target===seek&&!e.shiftKey)return
    if(e.key==='ArrowLeft'||e.key==='ArrowRight'){
      e.preventDefault();jump(cursor+(e.key==='ArrowLeft'?-1:1)*(e.shiftKey?10:1))
    }
  }
  function scrub(e){jump(frameAt(e.clientX-chart.getBoundingClientRect().left))}
  chart.onpointerdown=e=>{
    if(!e.isPrimary||e.button!==0)return
    chart.setPointerCapture(e.pointerId);scrub(e)
  }
  chart.onpointermove=e=>{if(chart.hasPointerCapture(e.pointerId))scrub(e)}
  function zoom(factor){
    state.zoom=clamp(state.zoom*factor,.25,3)
    renderMap()
  }
  el('miluvIn').onclick=()=>zoom(1.28)
  el('miluvOut').onclick=()=>zoom(1/1.28)
  map.onwheel=e=>{e.preventDefault();zoom(Math.exp(-clamp(e.deltaY,-180,180)*.002))}
  const pointers=new Map()
  let drag,pinch
  function gesture(){
    const [a,b]=[...pointers.values()]
    return {x:(a.clientX+b.clientX)/2,y:(a.clientY+b.clientY)/2,d:Math.max(1,Math.hypot(a.clientX-b.clientX,a.clientY-b.clientY))}
  }
  function pan(dx,dy){
    state.panX=clamp(state.panX+dx,-map.clientWidth,map.clientWidth)
    state.panY=clamp(state.panY+dy,-map.clientHeight,map.clientHeight)
  }
  map.onpointerdown=e=>{
    if(e.button!==0||pointers.size>=2)return
    map.setPointerCapture(e.pointerId)
    pointers.set(e.pointerId,e)
    if(pointers.size===2){pinch=gesture();drag=null}
    else drag={x:e.clientX,y:e.clientY}
  }
  map.onpointermove=e=>{
    const prev=pointers.get(e.pointerId)
    if(!prev)return
    pointers.set(e.pointerId,e)
    if(pointers.size===2){
      const g=gesture()
      pan(g.x-pinch.x,g.y-pinch.y);zoom(g.d/pinch.d);pinch=g
    }else if(drag){
      const dx=e.clientX-prev.clientX,dy=e.clientY-prev.clientY
      if(e.shiftKey||state.flat)pan(dx,dy)
      else{
        state.angle+=dx*.009
        state.pitch=clamp(state.pitch+dy*.007,.16,1.46)
      }
      renderMap()
    }
  }
  map.onpointerup=e=>{
    if(drag&&hit&&Math.hypot(e.clientX-drag.x,e.clientY-drag.y)<6){
      const bounds=map.getBoundingClientRect(),x=e.clientX-bounds.left,y=e.clientY-bounds.top
      const dist=hit.map(p=>Math.min(Math.hypot(x-p.cx,y-p.cy),Math.hypot(x-p.x,y-p.y)))
      if(Math.min(...dist)<26)choose('position',dist.indexOf(Math.min(...dist)))
    }
    pointers.delete(e.pointerId);drag=null
  }
  map.onlostpointercapture=map.onpointercancel=e=>{pointers.delete(e.pointerId);drag=null}
  let compact
  new ResizeObserver(()=>{
    if(!lab.open||board.hidden)return
    const narrow=map.clientWidth<650
    if(compact!==undefined&&compact!==narrow){
      state.detail=!narrow;pressed(el('miluvDetail'),state.detail)
    }
    compact=narrow;render()
  }).observe(board)
  function link(){
    if(/^#miluv(?:[/?]|$)/.test(location.hash))open()
    else if(lab.open)close()
  }
  window.addEventListener('hashchange',link)
  link()
})()
