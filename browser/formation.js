let panel='path',demoName='',selected='',hits=[],nearest=[],leaders=[],roster=[]
const coral='#ff8297',sky='#7ec3ff',lilac='#bd9aff'
const chapters=[
 [0,'正常飞行',mint,'四架领机撑起立体队形','先看目标与实测重合的状态，再依次检查后面四个时刻。','raw:9'],
 [100,'9 号机偏离',coral,'9 号机高出了 12 cm','其余成员仍在目标位置。选中 9 号机，看它与领机预测位置的偏差。','holdout:9'],
 [160,'全队上移',sky,'全队偏高，队形却没变','十架飞机一起升高 12 cm。跟踪误差变大，机间距离和队形内部关系保持不变。','raw:9'],
 [240,'立体队形压平',gold,'留出残差为零，队形却塌了','6 架跟随机仍符合领机确定的仿射关系。但 4 架领机落在同一平面，编队失去了高度。','actual_volume:team'],
 [340,'领机信号缺失',lilac,'4 号机缺测，暂停形变判断','17–18 秒无法重建完整的领机结构。仍有测量的飞机可以继续查看，不把缺失值算成零。','holdout:9']
]
const formationReady=()=>leaders.length===4
const sample=(key,i=frame)=>data.series.get(key)?.[i]?.value??null
function setupPanel(){
  camera=null;hits=[]
  leaders=data.summary.config.leaders
  selected=demoName==='tetra'?'9':data.ids[0]
  panel=formationReady()?'formation':'path'
  el('chapters').replaceChildren();el('members').replaceChildren()
  el('limit').value=''
  nearest=[]
  if(formationReady()){
    prepareCamera()
    nearest=data.time.map((_,i)=>{
      let d=Infinity,pair='',valid=0
      for(let j=0;j<data.ids.length;j++){
        const a=data.ids[j],p=data.tracks[a][i][1]
        if(!p)continue
        for(let k=j+1;k<data.ids.length;k++){
          const b=data.ids[k],q=data.tracks[b][i][1]
          if(!q)continue
          valid++
          const v=Math.hypot(...p.map((x,l)=>x-q[l]))
          if(v<d){d=v;pair=a+' ↔ '+b}
        }
      }
      return {d,pair,valid}
    })
    roster=data.ids.map(id=>{
      const b=document.createElement('button'),s=document.createElement('small')
      b.style.color=leaders.includes(id)?gold:mint
      b.append((leaders.includes(id)?'◆ ':'● ')+id,s)
      b.onclick=()=>focusRobot(id)
      el('members').append(b)
      return {id,b,s}
    })
  }
  if(demoName==='tetra'){
    for(const [i,label,color,,,key] of chapters){
      const btn=document.createElement('button'),time=document.createElement('b')
      time.textContent=fmt(seconds[i],2)+' s';btn.style.setProperty('--tone',color)
      btn.append(time,label)
      btn.onclick=()=>{stop();frame=i;selected=i===340?'4':'9';changePanel('formation',key)}
      el('chapters').append(btn)
    }
    frame=240;metric.value='actual_volume:team'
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
  for(const id of ['dashboard','transport','rows'])el(id).hidden=comparing
  el('comparison').hidden=!comparing
  const pairs=panel==='matrix'
  for(const id of ['matrix','vectorCard','pairSize'])el(id).hidden=!pairs
  for(const id of ['scene','story','stats','series'])el(id).hidden=pairs
  el('tags').hidden=!forming
  el('robot').hidden=forming
  el('analysis').hidden=!forming
  el('chapters').hidden=!forming
  set('sceneName',forming?'三维队形':'空间轨迹')
  el('legend').innerHTML=forming?'<i style="color:var(--gold)">◆ 领机</i><i style="color:var(--teal)">● 跟随机</i><i style="color:var(--blue)">┅ 目标</i><i>━ 实测</i>':'<i style="color:var(--gold)">┅ 参考</i><i style="color:var(--teal)">━ 原始估计</i>'
}
function changePanel(name,key){
  if(!data)return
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
function insight(){
  const forming=panel==='formation'
  const rank=sample('actual_rank:team'),vol=sample('actual_volume:team'),goal=sample('target_volume:team')
  const vals=data.ids.map(id=>sample('holdout:'+id)).filter(v=>v!=null)
  const err=vals.length?fmt(100*Math.max(...vals),2)+' cm':'—'
  const {metrics,frames,complete}=data.summary
  const stats=forming?[
    ['最大留出残差',err],['实测 / 目标秩',fmt(rank,0)+' / '+fmt(sample('target_rank:team'),0)],
    ['体积比 · 实测 / 目标',fmt(vol,2)+' / '+fmt(goal,2)],['最小奇异值 σ₃',fmt(sample('actual_sigma3:team'))]
  ]:[['完整帧',complete+' / '+frames],['评估时长',fmt(seconds.at(-1),2)+' s'],['原始 RMSE',fmt(metrics['raw:team']?.rmse)+' m'],['共享 RMSE',metrics['shared:team']?.rmse==null?'—':fmt(metrics['shared:team'].rmse)+' m']]
  for(const [i,[label,value]] of stats.entries()){
    const box=el('stats').children[i]
    box.firstChild.textContent=label;box.lastChild.textContent=value
  }
  set('stamp',fmt(seconds[frame],2)+' s')
  let caption=forming?'FORMATION':'TRAJECTORY',title=forming?'编队几何与跟踪':'轨迹与参考对照',desc=forming?'点选机号查看跟踪误差。秩与体积比反映领机结构，留出残差描述跟随机相对于领机的偏差。':'拖动空间图旋转，点击下方曲线跳转。统计范围为整个评估窗口。',ink=mint
  if(forming){
    if(rank==null)title='领机数据不完整'
    else if(rank<sample('target_rank:team'))title='实测队形发生降维'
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
    set('proximity',(valid?'最近 '+pair+' · '+fmt(d)+' m':'无可用机对')+'　有效 '+valid+' / '+data.ids.length*(data.ids.length-1)/2+(d<limit?'　低于间距阈值':''))
    el('proximity').style.color=d<limit?coral:dim
    el('breach').disabled=!nearest.some(p=>p.d<limit)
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
el('rate').onchange=stop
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
  function rotate(p){
    const [x,y,z]=p.map((a,j)=>a-center[j])
    const u=x*Math.cos(yaw)-y*Math.sin(yaw),v=x*Math.sin(yaw)+y*Math.cos(yaw)
    return [u,-v*Math.sin(pitch)-z*Math.cos(pitch)]
  }
  if(w<=60||h<=64)return
  const s=cameraFit(w,h)
  function project(p){
    const [x,y]=rotate(p)
    return [w/2+s*x,h/2+s*(y-camera.mid)]
  }
  const floor=center[2]+camera.low-.05
  const step=10**Math.floor(Math.log10(95/s))
  for(let k=-22;k<=22;k++)for(const swap of [false,true]){
    line(g,[-22,22].map(n=>project([center[0]+step*(swap?n:k),center[1]+step*(swap?k:n),floor])),k%5?'#5e89aa30':'#80aed950',1)
  }
  for(const side of [0,1]){
    const four=leaders.map(id=>get(id,side))
    if(!four.every(Boolean))continue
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
    if(!m)continue
    const [x,y]=project(m)
    if(r)line(g,[project(r),[x,y]],coral,1.8,[4,4])
    // Only merge coincident 3D positions. Never displace a marker to fit text.
    let hit=hits.find(t=>t.point.every((v,j)=>v===m[j]))
    if(!hit){hit={x,y,point:m,ids:[]};hits.push(hit)}
    hit.ids.push(id)
  }
  const mode=el('tags').value
  g.textBaseline='middle';g.textAlign='center';g.font='bold 13px Consolas, monospace'
  hits.sort((a,b)=>Number(a.ids.includes(selected))-Number(b.ids.includes(selected)))
  for(const {ids,x,y} of hits){
    const leader=ids.some(id=>leaders.includes(id)),color=leader?gold:mint
    const focus=ids.includes(selected)
    if(focus||ids.length>1){
      g.strokeStyle=focus?'white':mint;g.lineWidth=1.6
      g.beginPath();g.arc(x,y,focus?13:11,0,Math.PI*2);g.stroke()
    }
    g.save();g.shadowBlur=9;g.shadowColor=color
    dot(g,x,y,8,'#0c1d30')
    if(leader){g.translate(x,y);g.rotate(Math.PI/4);g.fillStyle=color;g.fillRect(-6,-6,12,12)}
    else dot(g,x,y,5.5,color)
    g.restore()
    if(ids.length>1)dot(g,x,y,3,'#11233b')
  }
  for(const {ids,x,y} of hits){
    if(mode==='none'||(mode==='focus'&&!ids.includes(selected)))continue
    const label=mode==='focus'?selected:ids.join('·')
    g.lineWidth=4;g.lineJoin='round';g.strokeStyle='#091322';g.fillStyle='#f3faff'
    g.strokeText(label,x,y-22,72);g.fillText(label,x,y-22,72)
  }
  const groups=hits.filter(t=>t.ids.length>1).map(t=>t.ids.join('·'))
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
