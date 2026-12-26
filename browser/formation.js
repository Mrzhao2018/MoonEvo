let panel='path',demoName='',selected='',hits=[],nearest=[],pairCount=0,leaders=[],roster=[]
const coral='#ff8297',sky='#7ec3ff',lilac='#bd9aff'
const mission=[
 [0,'巡航接近',mint,'4 米宽的队形，怎样过窄道？','十架飞机沿直线前进。前方通道只有 2.4 米宽，需要在入口前收窄。','holdout:9'],
 [40,'开始收拢',sky,'横向收拢，高度保持','四架领机开始向中线靠拢。9 号机的横向动作会比计划晚 1.2 秒。','holdout:9'],
 [92,'9 号滞后峰值',coral,'9 号机晚收拢 1.2 秒','模拟延迟让 9 号机向外偏了 63.6 cm。此时尚未进窄道，下图只对照宽度。','holdout:9'],
 [200,'穿过窄道',gold,'队形变窄，误差回到零','十架飞机已同步。队宽从 4 米缩到 1.6 米，左右各留 40 cm。这里按机体中心计算。','holdout:9'],
 [360,'恢复巡航',mint,'通过出口，恢复 4 米队宽','全队已重新展开。打开实验对比，检查这次滞后对各架飞机的影响。','holdout:9']
]
const chapters=[
 [0,'正常飞行',mint,'四架领机撑起立体队形','先看目标与实测重合的状态，再依次检查后面四个时刻。','raw:9'],
 [100,'9 号机偏离',coral,'9 号机高出了 12 cm','其余成员仍在目标位置。选中 9 号机，看它与领机预测位置的偏差。','holdout:9'],
 [160,'全队上移',sky,'全队偏高，队形却没变','十架飞机一起升高 12 cm。跟踪误差变大，机间距离和队形内部关系保持不变。','raw:9'],
 [240,'立体队形压平',gold,'留出残差为零，队形却塌了','6 架跟随机仍符合领机确定的仿射关系。但 4 架领机落在同一平面，编队失去了高度。','actual_volume:team'],
 [340,'领机信号缺失',lilac,'4 号机缺测，暂停形变判断','17–18 秒无法重建完整的领机结构。仍有测量的飞机可以继续查看，不把缺失值算成零。','holdout:9']
]
const formationReady=()=>leaders.length===4||(!demoName&&data.ids.length>1)
const sample=(key,i=frame)=>data.series.get(key)?.[i]?.value??null
function setupPanel(){
  camera=null;hits=[]
  leaders=data.summary.config.leaders
  selected=['corridor','tetra'].includes(demoName)?'9':data.ids[0]
  panel=formationReady()?'formation':'path'
  el('chapters').replaceChildren();el('members').replaceChildren()
  el('limit').value=''
  nearest=[];pairCount=0
  if(formationReady()){
    prepareCamera()
    // Reuse the core's configured pairs and validity mask. Two observations
    // can each match the anchor but exceed the allowed span together.
    const pairs=[]
    for(const [key,rows] of data.series){
      if(!key.startsWith('distance_abs:'))continue
      const [a,b]=key.slice('distance_abs:'.length).split('|')
      pairs.push({a,b,rows})
    }
    pairCount=pairs.length
    nearest=data.time.map((_,i)=>{
      let d=Infinity,pair='',valid=0
      for(const {a,b,rows} of pairs){
        if(rows[i]?.value==null)continue
        // The mask comes from the distance error, the alert uses actual metres.
        const p=data.tracks[a][i][1],q=data.tracks[b][i][1]
        valid++
        const v=Math.hypot(p[0]-q[0],p[1]-q[1],p[2]-q[2])
        if(v<d){d=v;pair=a+' ↔ '+b}
      }
      return {d,pair,valid}
    })
    el('nearest').disabled=!nearest.some(p=>p.valid)
    roster=data.ids.map(id=>{
      const b=document.createElement('button'),s=document.createElement('small')
      b.style.color=leaders.includes(id)?gold:mint
      b.append((leaders.includes(id)?'◆ ':'● ')+id,s)
      b.onclick=()=>focusRobot(id)
      el('members').append(b)
      return {id,b,s}
    })
  }
  if(['tetra','corridor'].includes(demoName)){
    const pass=demoName==='corridor'
    for(const [i,label,color,,,key] of pass?mission:chapters){
      const btn=document.createElement('button'),time=document.createElement('b')
      time.textContent=fmt(seconds[i],2)+' s';btn.style.setProperty('--tone',color)
      btn.append(time,label)
      btn.onclick=()=>{stop();frame=i;selected=i===340?'4':'9';changePanel('formation',key)}
      el('chapters').append(btn)
    }
    frame=pass?92:240;metric.value=pass?'holdout:9':'actual_volume:team'
  }else if(demoName==='timing'){
    frame=95;metric.value='raw:A'
  }else if(demoName==='slam'){
    frame=300
  }else if(demoName==='direction'){
    frame=120;metric.value='relative_position_m:A|B'
  }
  if(![...el('experiment').options].some(o=>o.value===''))el('experiment').add(new Option('本地文件',''))
  el('experiment').value=demoName
  grid();selectTab()
}
function selectTab(){
  for(const b of document.querySelectorAll('[data-panel]')){
    b.disabled=!data||(b.dataset.panel==='matrix'&&!pairKey)||(b.dataset.panel==='formation'&&!formationReady())
    b.setAttribute('aria-pressed',b.dataset.panel===panel)
  }
  const forming=panel==='formation'
  const comparing=panel==='compare'
  for(const id of ['dashboard','transport','rows','incidents','motion'])el(id).hidden=comparing
  el('comparison').hidden=!comparing
  el('residualPanel').hidden=comparing||data.ids.length!==1
  el('driftPanel').hidden=comparing||!Object.keys(data.travel).length
  const pairs=panel==='matrix'
  for(const id of ['matrix','vectorCard','pairSize'])el(id).hidden=!pairs
  for(const id of ['scene','story','stats','series'])el(id).hidden=pairs
  el('route').hidden=!forming||demoName!=='corridor'
  el('tags').hidden=!forming
  el('robot').hidden=forming
  el('analysis').hidden=!forming
  el('chapters').hidden=!forming||!demoName
  el('collapse').hidden=leaders.length!==4
  set('sceneName',forming&&demoName==='corridor'?'窄道 · 2.4 m':forming?'三维队形':'空间轨迹')
  el('legend').innerHTML=forming&&!leaders.length?'<i style="color:var(--blue)">● 参考</i><i style="color:var(--teal)">● 实测</i><i>┅ 偏差</i>':forming&&demoName==='corridor'?'<i style="color:var(--gold)">◆ 领机</i><i style="color:var(--teal)">● 跟随机</i><i style="color:var(--blue)">● 目标</i><i style="color:var(--pink)">┅ 滞后</i>':forming?'<i style="color:var(--gold)">◆ 领机</i><i style="color:var(--teal)">● 跟随机</i><i style="color:var(--blue)">┅ 目标</i><i>━ 实测</i>':'<i style="color:var(--gold)">┅ 参考</i><i style="color:var(--teal)">━ 原始估计</i>'
}
function changePanel(name,key){
  if(!data)return
  if(workspace)workspaceTab('')
  panel=name;selectTab()
  if(name==='compare'){stop();showComparison();return}
  if(panel==='matrix'){selectPair();return}
  robot.value=''
  metric.value=key||'raw:'+selected
  resetView();selectSeries()
}
for(const b of document.querySelectorAll('[data-panel]'))b.onclick=()=>changePanel(b.dataset.panel)
function focusRobot(id){
  selected=id;metric.value='raw:'+id;selectSeries()
}
// Fixed ±2.4 m lateral scale. Compare widths regardless of longitudinal position.
function widthGauge(lateral){
  const [g,w]=canvas('widthGauge')
  const actual=[Math.min(...lateral),Math.max(...lateral)]
  const targets=data.ids.map(id=>data.tracks[id][frame][0][1])
  const goal=[Math.min(...targets),Math.max(...targets)]
  const x=v=>w*(.5+v/4.8)
  const width=a=>fmt(a[1]-a[0],2)+' m'
  el('widthGauge').setAttribute('aria-label','宽度对照，目标 '+width(goal)+'，实测 '+width(actual)+'，通道 2.40 m')
  g.font='12px system-ui'
  g.textAlign='center'
  g.fillStyle=gold;g.fillText('通道宽 2.40 m',w/2,13)
  g.fillStyle=sky;g.textAlign='left';g.fillText('目标 '+width(goal),0,13)
  g.fillStyle=mint;g.textAlign='right';g.fillText('实测 '+width(actual),w,13)
  g.fillStyle='#070f1b';g.fillRect(0,20,w,36)
  g.fillStyle='#ffbf7017';g.fillRect(w*.25,20,w*.5,36)
  for(const v of [-1.2,0,1.2])line(g,[[x(v),20],[x(v),56]],v?gold:'#62809c',1,[3,3])
  for(const [range,y,color] of [[goal,30,sky],[actual,46,mint]]){
    line(g,range.map(v=>[x(v),y]),color,3)
    for(const v of range)dot(g,x(v),y,3.5,color)
  }
  const target=data.tracks['9'][frame][0][1],observed=data.tracks['9'][frame][1][1]
  if(Math.abs(target-observed)>.001){
    line(g,[[x(target),46],[x(observed),46]],coral,4)
    dot(g,x(observed),46,4,coral)
  }
}
function insight(){
  const forming=panel==='formation'
  const rank=sample('actual_rank:team'),vol=sample('actual_volume:team'),goal=sample('target_volume:team')
  const vals=data.ids.map(id=>sample('holdout:'+id)).filter(v=>v!=null)
  const err=vals.length?fmt(100*Math.max(...vals),2)+' cm':'—'
  const {metrics,frames,complete}=data.summary
  const pass=forming&&demoName==='corridor'
  const points=pass?data.ids.map(id=>data.tracks[id][frame][1]):[]
  const lateral=points.map(p=>p[1])
  el('widthGauge').hidden=!pass
  if(pass)widthGauge(lateral)
  const walls=points.map(([x,y])=>Math.hypot(Math.max(0,Math.abs(x)-1.5),Math.max(0,1.2-Math.abs(y))))
  const timing=demoName==='timing'?data.summary.control.A:null
  const stats=timing?[
    ['Y 轴估计时移',fmt(timing.axes.y.lag?.seconds)+' s'],['有效配对',timing.sampling.paired+' / '+frames],
    ['最大配对时差',fmt(Number(timing.sampling.max_skew_ns)/1e6,1)+' ms'],['分析网格周期',fmt(Number(timing.sampling.period_ns)/1e6,1)+' ms']
  ]:pass?[
    ['9 号留出残差',fmt(sample('holdout:9')*100,1)+' cm'],['实测队宽',fmt(Math.max(...lateral)-Math.min(...lateral),2)+' m'],
    ['最近机间距',fmt(nearest[frame].d,2)+' m'],['中心至侧墙',fmt(Math.min(...walls),2)+' m']
  ]:forming&&!leaders.length?[
    ['完整帧',complete+' / '+frames],['最近机间距',nearest[frame].valid?fmt(nearest[frame].d)+' m':'—'],
    ['当前有效机对',String(nearest[frame].valid)],['原始 RMSE',fmt(metrics['raw:team']?.rmse)+' m']
  ]:forming?[
    ['最大留出残差',err],['实测 / 目标秩',fmt(rank,0)+' / '+fmt(sample('target_rank:team'),0)],
    ['体积比 · 实测 / 目标',fmt(vol,2)+' / '+fmt(goal,2)],['最小奇异值 σ₃',fmt(sample('actual_sigma3:team'))]
  ]:metrics['sim3:team']?[
    ['完整帧',complete+' / '+frames],['Sim(3) 尺度',fmt(data.summary.alignment.transforms.sim3.scale,5)],
    ['原始 RMSE',fmt(metrics['raw:team'].rmse)+' m'],['Sim(3) RMSE',fmt(metrics['sim3:team'].rmse)+' m']
  ]:[['完整帧',complete+' / '+frames],['评估时长',fmt(seconds.at(-1),2)+' s'],['原始 RMSE',fmt(metrics['raw:team']?.rmse)+' m'],['共享 RMSE',metrics['shared:team']?.rmse==null?'—':fmt(metrics['shared:team'].rmse)+' m']]
  for(const [i,[label,value]] of stats.entries()){
    const box=el('stats').children[i]
    box.firstChild.textContent=label;box.lastChild.textContent=value
  }
  set('stamp',fmt(seconds[frame],2)+' s')
  let caption=forming?'FORMATION':'TRAJECTORY',title=forming?'编队几何与跟踪':'轨迹与参考对照',desc=forming?'点选机号查看跟踪误差。秩与体积比反映领机结构，留出残差描述跟随机相对于领机的偏差。':'拖动空间图旋转，点击下方曲线跳转。统计范围为整个评估窗口。',ink=mint
  if(forming){
    if(!leaders.length){
      title='当前队形与机间距'
      desc='点击成员查看跟踪误差，设置最小间距后可跳到下一次越界。蓝点表示参考位置。'
    }else if(rank==null)title='领机数据不完整'
    else if(rank<sample('target_rank:team'))title='实测队形发生降维'
    if(pass){
      const index=mission.findLastIndex(([i])=>frame>=i)
      ;[,,ink,title,desc]=mission[index]
      if(frame>=64&&frame<92){title='9 号机开始收拢';desc='9 号机沿相同路线收拢，但比领机晚了 1.2 秒。粉色虚线表示横向偏差。'}
      if(frame>92&&frame<144){title='9 号机正在追上队形';desc='横向偏差正在减小。第 7.2 秒，9 号机回到目标位置。'}
      if(frame>=144&&frame<200){title='9 号机已回到队形';desc='前排已进入窄道。留出残差回到零，侧墙间隙按机体中心计算。';ink=mint}
      if(frame>200&&frame<280){title='保持窄队形通过';desc='前排逐渐离开通道，等最后一排过出口后再展开。'}
      if(frame>=280&&frame<360){title='后排通过出口，开始展开';desc='十架飞机同步增大横向间距，跟随机仍在各自的目标位置。';ink=sky}
      caption='任务 0'+(index+1)+' / 05'
      for(const [j,b] of [...el('chapters').children].entries())b.setAttribute('aria-pressed',index===j)
    }
    if(demoName==='tetra'){
      const index=chapters.findLastIndex(([i])=>frame>=i)
      ;[,,ink,title,desc]=chapters[index]
      if(frame>=88&&frame<100){title='9 号机正在升高';desc='只有 9 号机开始偏离，留出残差随之增大。';ink=coral}
      if(frame>=128&&frame<140){title='9 号机正在回落';desc='跟踪误差和留出残差同时减小。'}
      if(frame>=140&&frame<148){title='9 号机回到目标位置';desc='跟踪误差和留出残差都已恢复。';ink=mint}
      if(frame>=148&&frame<160){title='全队同步上移';desc='各机一起升高，间距保持不变。';ink=sky}
      if(frame>=220&&frame<240){title='队形正在压平';desc='四架领机逐渐靠近同一平面。观察体积比如何减小。';ink=gold}
      if(frame>=300&&frame<320){title='队形正在展开';desc='8 号领机重新升起，跟随机随之恢复高度。';ink=mint}
      if(frame>=320&&frame<340){title='立体队形恢复';desc='领机重新撑起四面体，实测体积比回到目标值。';ink=mint}
      if(frame>=360){title='领机数据恢复';desc='4 号机重新出现，四面体结构恢复，队形评估继续。';ink=mint}
      caption='事件 0'+(index+1)+' / 05'
      for(const [j,b] of [...el('chapters').children].entries())b.setAttribute('aria-pressed',index===j)
    }
    for(const {id,b,s} of roster){
      const e=sample('raw:'+id)
      s.textContent=e==null?'缺测':fmt(e*100,1)+' cm'
      b.setAttribute('aria-pressed',id===selected)
    }
    const {d,pair,valid}=nearest[frame],limit=el('limit').valueAsNumber
    set('proximity',(valid?'最近 '+pair+' · '+fmt(d)+' m':'无可用机对')+'　有效 '+valid+' / '+pairCount+(d<limit?'　低于间距阈值':''))
    el('proximity').style.color=d<limit?coral:dim
    el('breach').disabled=!nearest.some(p=>p.d<limit)
  }else if(demoName==='slam'){
    caption='SLAM　 /　合成回环'
    title='校正了尺度，弯道还偏多少？'
    desc='估计轨迹整体放大了 25%，并有坐标系偏移。第 12–18 秒另有局部形变。切换配准前后，点击峰值查看仍未消除的误差。'
  }else if(timing){
    caption='异步采样 · 变道'
    if(frame<60){title='向前匀速，准备变道';desc='参考与估计采样相差 6–9 ms。打开下方采样质量面板，查看时移分析使用的连续段。'}
    else if(frame<128){title='横向动作慢了 400 ms';desc='变道时，估计轨迹落在参考轨迹下方。粉色误差带标出超过阈值的时段，Y 轴时移由轨迹估计。';ink=coral}
    else if(frame<180){title='变道完成，横向偏差消失';desc='两条轨迹在新车道重合。下一段有 10 帧缺测，可点击下方紫色色带定位。'}
    else if(frame<190){title='连续 10 帧没有观测';desc='缺测期间只显示参考位置。时移分析在缺口前停止，速度和加速度差分也不会跨过缺口。';ink=lilac}
    else{title='观测恢复，继续前进';desc='恢复后的 50 帧参与跟踪评估。时移估计只采用缺口前更长的连续段。'}
  }else if(demoName==='direction'){
    title='间距没变，方位却变了';desc='B 绕 A 转过 90°。在第 6 秒，间距误差为零，但从 A 看 B 的位置误差达到 1.414 m。'
  }else if(demoName==='pair'){
    title='两机对齐后，为什么还差 20 cm？';desc='独立配准消除了各机偏移。共享配准保留了编队内部的偏差，实际间距仍是 1.2 m。'
  }
  set('phase',caption);el('phase').style.color=ink;set('headline',title);set('detail',desc)
}
el('limit').oninput=insight
el('nearest').onclick=()=>seek(nearest.reduce((k,p,i)=>p.d<nearest[k].d?i:k,0))
el('collapse').onclick=()=>{
  const v=data.series.get('actual_volume:team')
  const i=v.reduce((j,p,k)=>p?.value!=null&&(j<0||p.value<v[j].value)?k:j,-1)
  if(i>=0){metric.value='actual_volume:team';seek(i);selectSeries()}
}
el('breach').onclick=()=>{
  for(let j=1;j<=nearest.length;j++){
    const i=(frame+j)%nearest.length
    if(nearest[i].d<el('limit').valueAsNumber)return seek(i)
  }
}
el('prev').onclick=()=>seek(Math.max(0,frame-1))
el('next').onclick=()=>seek(Math.min(seconds.length-1,frame+1))
// Follow the reference centroid. Fit the entire recording once, including
// every yaw, so closing a gap or rotating the view never pumps the zoom.
let camera
function prepareCamera(){
  const centers=data.time.map((_,i)=>{
    const refs=data.ids.map(id=>data.tracks[id][i][0])
    if(!refs.every(Boolean))return null
    return [0,1,2].map(j=>refs.reduce((v,p)=>v+p[j],0)/refs.length)
  })
  let last=-1
  centers.forEach((p,i)=>{
    if(!p)return
    for(let k=last+1;k<i;k++)centers[k]=last<0?p:p.map((v,j)=>v+(centers[last][j]-v)*(i-k)/(i-last))
    last=i
  })
  const fallback=data.ids.flatMap(id=>data.tracks[id][0]).find(Boolean)||[0,0,0]
  for(let i=last+1;i<centers.length;i++)centers[i]=centers[last]||fallback
  let radius=.05,low=Infinity
  const envelope=[]
  centers.forEach(([x,y,z],i)=>{
    for(const id of data.ids)for(const p of data.tracks[id][i])if(p){
      const r=Math.hypot(p[0]-x,p[1]-y),dz=p[2]-z
      radius=Math.max(radius,r);low=Math.min(low,dz)
      envelope.push([r,dz])
    }
  })
  camera={centers,radius,low,envelope}
}
function cameraFit(w,h){
  if(camera.pitch!==pitch){
    let top=Infinity,bottom=-Infinity
    for(const [r,z] of camera.envelope){
      const y=-z*Math.cos(pitch),dy=r*Math.abs(Math.sin(pitch))
      top=Math.min(top,y-dy);bottom=Math.max(bottom,y+dy)
    }
    Object.assign(camera,{pitch,mid:(top+bottom)/2,height:Math.max(.1,bottom-top)})
  }
  return Math.min((w-60)/(2*camera.radius),(h-64)/camera.height)*zoom
}
el('tags').onchange=scene
// Fixed world coordinates make the passage slide past the tracking camera.
function passage(g,project,cx){
  const path=(pts,c,width=1,dash=[])=>line(g,pts.map(project),c,width,dash)
  function face(pts,c){
    g.beginPath()
    for(const p of pts)g.lineTo(...project(p))
    g.closePath();g.fillStyle=c;g.fill()
  }
  for(let x=Math.floor(cx)-11;x<=Math.ceil(cx)+11;x++){
    path([[x,-6,0],[x,6,0]],'#78a7d431')
    path([[x-.15,-.12,.01],[x,.0,.01],[x-.15,.12,.01]],'#71f1dd99',2)
  }
  for(let y=-6;y<=6;y++)path([[cx-12,y,0],[cx+12,y,0]],'#78a7d431')
  face([[-1.5,-1.2,0],[1.5,-1.2,0],[1.5,1.2,0],[-1.5,1.2,0]],'#4ce6d31c')
  for(const sign of [-1,1]){
    const y=sign*1.2,b=sign*2.5
    face([[-1.5,y,0],[1.5,y,0],[1.5,y,3.25],[-1.5,y,3.25]],'#edaa5018')
    face([[-1.5,y,3.25],[1.5,y,3.25],[1.5,b,3.25],[-1.5,b,3.25]],'#f6aa4524')
    for(const z of [0,3.25])path([[-1.5,y,z],[1.5,y,z]],'#ffc274cc',2)
    for(const x of [-1.5,1.5]){
      face([[x,y,0],[x,b,0],[x,b,3.25],[x,y,3.25]],'#ffbd6512')
      path([[x,b,0],[x,y,0],[x,y,3.25],[x,b,3.25]],'#ffbc6abb',1.5)
      path([[x,y,0],[x,y,3.25]],'#fbe3b7',2,[5,7])
    }
    for(let i=0;i<12;i++){
      const x=-1.5+i*.25
      path([[x,y,3.25],[x+.22,y+sign*.25,3.25]],'#ffbe6ca3',2)
    }
  }
}
// Fixed overview of the full route. Height is deliberately omitted here.
function routeView(get,cx){
  const [g,w,h]=canvas('route')
  const x=v=>w*(.5+v/20),y=v=>h/2-v*12
  for(const top of [0,y(-1.2)]){
    g.fillStyle='#49382a';g.fillRect(x(-1.5),top,w*.15,y(1.2))
  }
  for(const sign of [-1,1])line(g,[[x(-1.5),y(1.2*sign)],[x(1.5),y(1.2*sign)]],gold,1.5)
  line(g,[[0,h/2],[w,h/2]],'#577694',1,[4,6])
  line(g,[[0,h-2],[x(cx),h-2]],mint,2)
  g.fillStyle='#ffd196';g.textAlign='center'
  g.fillText(w>630?'入口 → 出口':'通道 →',w/2,15)
  g.fillStyle=dim;g.fillText('俯视',w/2,h-7)
  for(const id of data.ids){
    const [a,b]=get(id,1)
    if(id==='6')continue // 5 and 6 share XY at different altitudes.
    const focus=id===selected||(id==='5'&&selected==='6')
    dot(g,x(a),y(b),focus?4.4:3.5,leaders.includes(id)?gold:id==='9'&&sample('holdout:9')>.001?coral:mint)
    if(id==='5')dot(g,x(a),y(b),1.8,'#081727')
  }
}
el('route').onclick=e=>seek(Math.max(0,Math.min(seconds.length-1,Math.round(((e.offsetX/e.target.clientWidth-.5)*20/.75+10)*20))))
function formationScene(){
  const [g,w,h]=canvas('map')
  function between(p,q){
    if(!blend||!p||!q)return p
    return p.map((v,j)=>v+(q[j]-v)*blend)
  }
  const get=(id,k)=>between(data.tracks[id][frame][k],data.tracks[id][frame+1]?.[k])
  hits=[]
  if(!camera.envelope.length){set('scale','无可用位置');return}
  const center=between(camera.centers[frame],camera.centers[frame+1])
  if(w<=60||h<=64)return
  const pass=demoName==='corridor'
  const s=pass?Math.min(w/9,h/6.2)*zoom:cameraFit(w,h)
  const project=projection(center,pass?w*(w<540?.435:.40):w/2,pass?h*.47:h/2,s,
    pass?18:4*(camera.radius+camera.height+Math.abs(camera.mid)),pass?0:camera.mid)
  const floor=center[2]+camera.low-.05
  const step=10**Math.floor(Math.log10(95/s))
  if(pass){
    routeView(get,center[0])
    passage(g,project,center[0])
  }else for(let k=-22;k<=22;k++)for(const swap of [false,true]){
    const base=center.map(v=>Math.round(v/step))
    const segment=[-22,22].map(n=>[step*(base[0]+(swap?n:k)),step*(base[1]+(swap?k:n)),floor])
    line(g,project.segment(segment),(base[swap?1:0]+k)%5?'#5e89aa30':'#80aed950',1)
  }
  for(const id of data.ids){
    const p=get(id,1)
    if(!p)continue
    const focus=id===selected
    const color=pass&&id==='9'&&sample('holdout:9')>.001?coral:leaders.includes(id)?gold:mint
    groundShadow(g,project([p[0],p[1],pass?0:floor]),project(p),focus?'#c1dfff99':'#8bdcd74a')
    if(pass||focus||data.ids.length<=12){
      const trail=data.tracks[id].slice(Math.max(0,frame-20),frame+1).map(t=>t[1]&&project(t[1]))
      trail.push(project(p))
      trailLight(g,trail,color,focus?3.5:1.6)
    }
  }
  for(const side of [0,1]){
    if(pass&&!side)continue
    const four=leaders.map(id=>get(id,side))
    if(four.length!==4||!four.every(Boolean))continue
    const p=four.map(project)
    for(let i=0;i<4;i++){
      g.beginPath();p.forEach(([x,y],j)=>{if(i!==j)g.lineTo(x,y)})
      g.fillStyle=side?'#42ffde14':'#4c98ff10';g.fill()
      for(let j=i+1;j<4;j++)line(g,[p[i],p[j]],side?mint:sky,side?2:1.5,side?[]:[6,5])
    }
  }
  for(const id of data.ids){
    const r=get(id,0),m=get(id,1)
    if(r)dot(g,...project(r),4,sky)
    if(pass&&id==='9'&&sample('holdout:9')>.08){
      g.strokeStyle=sky;g.lineWidth=1.5;g.beginPath()
      g.arc(...project(r),8,0,Math.PI*2);g.stroke()
    }
    if(!m)continue
    const [x,y]=project(m)
    if(r)line(g,[project(r),[x,y]],coral,pass?3:1.8,[4,4])
    // Only merge coincident 3D positions. Never displace a marker to fit text.
    let hit=hits.find(t=>t.point.every((v,j)=>v===m[j]))
    if(!hit){hit={x,y,point:m,ids:[]};hits.push(hit)}
    hit.ids.push(id)
  }
  const mode=el('tags').value
  g.textBaseline='middle';g.textAlign='center';g.font='bold 13px Consolas, monospace'
  hits.sort((a,b)=>Number(a.ids.includes(selected))-Number(b.ids.includes(selected))||project.depth(b.point)-project.depth(a.point))
  for(const {ids,x,y} of hits){
    const leader=ids.some(id=>leaders.includes(id))
    const color=leader?gold:pass&&ids.includes('9')&&sample('holdout:9')>.001?coral:mint
    const focus=ids.includes(selected)
    if(focus||ids.length>1){
      g.strokeStyle=focus?'white':mint;g.lineWidth=1.6
      g.beginPath();g.arc(x,y,focus?13:11,0,Math.PI*2);g.stroke()
    }
    g.save();g.shadowBlur=10;g.shadowColor=color
    const k=perspective?Math.max(.76,Math.min(1.24,1-project.depth(get(ids[0],1))/(pass?12:5*camera.radius))):1
    g.translate(x,y);g.scale(k,k);g.translate(-x,-y)
    dot(g,x,y,8,'#0c1d30')
    if(leader){g.translate(x,y);g.rotate(Math.PI/4);g.fillStyle=color;g.fillRect(-6,-6,12,12)}
    else dot(g,x,y,5.5,color)
    if(!leader)dot(g,x-1.4,y-1.5,1.8,'#ffffffaa')
    g.restore()
    if(ids.length>1)dot(g,x,y,3,'#11233b')
  }
  for(const {ids,x,y} of hits){
    if(mode==='none'||(mode==='focus'&&!ids.includes(selected)))continue
    const label=mode==='focus'?selected:ids.join('·')
    g.lineWidth=4;g.lineJoin='round';g.strokeStyle='#091322';g.fillStyle='#f3faff'
    const offset=pass&&ids.includes('9')?22:-22
    g.strokeText(label,x,y+offset,72);g.fillText(label,x,y+offset,72)
  }
  const rotation=data.orientations[selected]?.[frame]
  const target=hits.find(t=>t.ids.includes(selected))
  if(rotation&&target)axes3D(g,target.x,target.y,20,rotation)
  spatialKey(g,w,h,rotation)
  const groups=hits.filter(t=>t.ids.length>1).map(t=>t.ids.join('·'))
  if(pass){set('scale','俯视空心点为 5、6 号 · 点击航线跳转');return}
  set('scale','网格 '+step.toPrecision(2)+' m'+(groups.length?' · 同位 '+groups.join(' / '):''))
}
map.onpointerup=e=>{
  if(panel!=='formation'||!drag||Math.hypot(e.clientX-drag[0],e.clientY-drag[1])>5)return
  const distance=p=>Math.hypot(e.offsetX-p.x,e.offsetY-p.y)
  const near=hits.filter(t=>distance(t)<17).sort((a,b)=>distance(a)-distance(b))
  if(near.length){
    const ids=near[0].ids
    focusRobot(ids[(ids.indexOf(selected)+1)%ids.length])
  }
}
