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
  leaders=data.summary.config.leaders
  selected=demoName==='tetra'?'9':data.ids[0]
  panel=formationReady()?'formation':'path'
  el('chapters').replaceChildren();el('members').replaceChildren()
  el('limit').value=''
  nearest=[]
  if(formationReady()){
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
      if(frame>=140&&frame<160){title='9 号机回到目标位置';desc='偏离持续 2 秒，跟踪误差和留出残差都已恢复。';ink=mint}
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
function formationScene(){
  const [g,w,h]=canvas('map')
  const get=(id,k)=>data.tracks[id][frame][k]
  const points=data.ids.flatMap(id=>data.tracks[id][frame]).filter(Boolean)
  hits=[]
  if(!points.length){set('scale','无可用位置');return}
  const center=[0,1,2].map(j=>points.reduce((a,p)=>a+p[j],0)/points.length)
  function rotate(p){
    const [x,y,z]=p.map((a,j)=>a-center[j])
    const u=x*Math.cos(yaw)-y*Math.sin(yaw),v=x*Math.sin(yaw)+y*Math.cos(yaw)
    return [u,-v*Math.sin(pitch)-z*Math.cos(pitch)]
  }
  const bounds=[0,1].map(j=>points.map(p=>rotate(p)[j]))
  const mid=bounds.map(a=>(Math.max(...a)+Math.min(...a))/2)
  const s=Math.min(...bounds.map((a,j)=>(j?h*.73:w*.76)/Math.max(.1,Math.max(...a)-Math.min(...a))))*zoom
  function project(p){
    const [x,y]=rotate(p)
    return [w/2+s*(x-mid[0]),h/2+s*(y-mid[1])]
  }
  const floor=Math.min(...points.map(p=>p[2]))-.05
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
    const p=project(m),color=leaders.includes(id)?gold:mint
    const tail=data.tracks[id].slice(Math.max(0,frame-15),frame+1).map(t=>t[1]&&project(t[1]))
    if(!tail.some((p,i)=>i&&p&&tail[i-1]&&Math.hypot(p[0]-tail[i-1][0],p[1]-tail[i-1][1])>s*.09))line(g,tail,color+'8c',2)
    if(r)line(g,[project(r),p],coral,1.8,[4,4])
    let tag=p
    for(let n=0;n<80&&hits.some(t=>Math.hypot(t.x-tag[0],t.y-tag[1])<34);n++){
      const a=n*2.4,d=35+Math.floor(n/8)*12
      tag=[Math.max(16,Math.min(w-16,p[0]+d*Math.cos(a))),Math.max(16,Math.min(h-16,p[1]+d*Math.sin(a)))]
    }
    hits.push({id,x:tag[0],y:tag[1],color})
    if(tag!==p){line(g,[p,tag],color,1,[3,3]);dot(g,...p,4,color)}
  }
  g.textBaseline='middle';g.textAlign='center';g.font='bold 14px Consolas'
  for(const {id,x,y,color} of hits){
    if(id===selected){g.strokeStyle='white';g.lineWidth=2;g.beginPath();g.arc(x,y,20,0,7);g.stroke()}
    g.shadowBlur=15;g.shadowColor=color
    dot(g,x,y,15,'#102338');g.shadowBlur=0
    if(leaders.includes(id)){g.save();g.translate(x,y);g.rotate(Math.PI/4);g.fillStyle=color;g.fillRect(-11,-11,22,22);g.restore()}
    else dot(g,x,y,12,color)
    g.fillStyle='#051928';g.fillText(id.slice(0,4),x,y,23)
  }
  set('scale','网格 '+step.toPrecision(2)+' m · 短引线连接重叠点')
}
map.onpointerup=e=>{
  if(panel!=='formation'||!drag||Math.hypot(e.clientX-drag[0],e.clientY-drag[1])>5)return
  const t=hits.find(p=>Math.hypot(e.offsetX-p.x,e.offsetY-p.y)<17)
  if(t)focusRobot(t.id)
}
