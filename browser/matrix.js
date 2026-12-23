const pairType=el('pairType'),pink='#ff8297'
let pairCells=[],pairKey='',vectorYaw=-.42,vectorPitch=.72,vectorDrag
const difference=(p,q)=>p.map((v,i)=>v-q[i])
function pairValues(a,b,i){
  const key=a+'|'+b,reverse=b+'|'+a
  const distanceKey=data.series.has('distance_abs:'+key)?key:reverse
  const dist=data.series.get('distance_abs:'+distanceKey)?.[i]
  if(dist?.value==null)return null
  const [ar,ax]=data.tracks[a][i],[br,bx]=data.tracks[b][i]
  const body=data.vectors[key]?.[i]
  const [ref,est]=body||[difference(br,ar),difference(bx,ax)]
  const delta=Math.hypot(...difference(ref,est))
  const angle=sample('relative_rotation_deg:'+distanceKey,i)
  return {ref,est,body:!!body,angle,distance:dist.value*100,position:delta*100,lines:dist.lines}
}
function grid(){
  const ids=data.ids.slice().sort((a,b)=>a.localeCompare(b,'en',{numeric:true}))
  const holder=el('grid'),table=document.createElement('table')
  holder.replaceChildren(table);pairCells=[]
  function heading(row,title){
    const th=document.createElement('th');th.textContent=title;row.append(th)
  }
  const header=table.insertRow();heading(header,'↘')
  for(const id of ids)heading(header,id)
  for(const a of ids){
    const tr=table.insertRow();heading(tr,a)
    for(const b of ids){
      const td=tr.insertCell()
      if(a===b){td.textContent='·';continue}
      const btn=document.createElement('button')
      const key=a+'|'+b
      btn.disabled=!Object.hasOwn(data.vectors,key)
      btn.onclick=()=>{pairKey=key;selectPair()}
      td.append(btn);pairCells.push({a,b,key,btn})
    }
  }
  const available=Object.keys(data.vectors)
  pairKey=demoName==='corridor'?'4|9':demoName==='tetra'?'2|9':available[0]
  holder.classList.toggle('corridor',demoName==='corridor')
  holder.classList.toggle('small',ids.length<=4)
  pairType.options[2].disabled=!Object.entries(data.summary.metrics).some(([k,m])=>k.startsWith('relative_rotation_deg:')&&m.valid)
  pairType.value=['direction','corridor'].includes(demoName)?'position':'distance'
}
function selectPair(){
  const [a,b]=pairKey.split('|')
  series=data.time.map((_,i)=>{
    const v=pairValues(a,b,i)
    if(!v)return null
    return {value:v[pairType.value],lines:v.lines}
  })
  peak=-1
  series.forEach((item,i)=>{
    if(item?.value!=null&&(peak<0||item.value>series[peak].value+1e-9))peak=i
  })
  el('peak').disabled=peak<0
  draw()
}
pairType.onchange=selectPair
el('swap').onclick=()=>{pairKey=pairKey.split('|').reverse().join('|');selectPair()}
function heatmap(){
  const cap=pairType.value==='angle'?90:pairType.value==='position'?150:50
  const symbol=pairType.value==='angle'?'°':'cm'
  set('scaleNote','0 – '+cap+' '+symbol+' · 超出按上限着色')
  for(const {a,b,key,btn} of pairCells){
    const v=pairValues(a,b,frame)?.[pairType.value]
    btn.textContent=fmt(v,1)
    btn.setAttribute('aria-pressed',key===pairKey)
    btn.setAttribute('aria-label',a+' → '+b+' '+(v==null?'不可用':fmt(v,2)+' '+symbol))
    btn.style.background=v==null?'#111c2d':'hsl('+(192+166*Math.pow(Math.min(1,v/cap),.55))+' 59% '+(21+17*Math.min(1,v/cap))+'%)'
  }
  const [a,b]=pairKey.split('|'),r=pairValues(a,b,frame)
  set('pairName',a+' → '+b+' · '+(!r?'不可用':r.body?'观察者机体系':'世界坐标系'))
  set('pairNote',r?'间距 '+fmt(r.distance,2)+' cm　位置 '+fmt(r.position,2)+' cm　旋转 '+(r.angle==null?'—':fmt(r.angle,2)+'°'):'缺测、匹配跨度超限或机对未配置')
  set('pairSize',peak<0?'无可用样本':'峰值 '+fmt(series[peak].value,2)+' '+symbol+' · '+fmt(seconds[peak],2)+' s')
  vectorPlot(r)
}
function vectorPlot(r){
  const [g,w,h]=canvas('vectors')
  if(!r)return
  const origin=[w/2,h/2],radius=Math.max(.001,Math.hypot(...r.ref),Math.hypot(...r.est))
  function project([x,y,z]){
    const mag=.42*Math.min(w,h)/radius
    const u=x*Math.cos(vectorYaw)-y*Math.sin(vectorYaw),v=x*Math.sin(vectorYaw)+y*Math.cos(vectorYaw)
    return [w/2+mag*u,h/2-mag*(v*Math.sin(vectorPitch)+z*Math.cos(vectorPitch))]
  }
  for(let k=-5;k<=5;k++)for(const swap of [false,true]){
    line(g,[-radius,radius].map(v=>project(swap?[v,k*radius/5,0]:[k*radius/5,v,0])),'#4c739544',1)
  }
  for(const i of [0,1,2]){
    const end=project([0,1,2].map(k=>i===k?radius:0))
    line(g,[origin,end],dim,1,[3,6]);g.fillStyle=dim;g.fillText('XYZ'[i],end[0]+5,end[1]-6)
  }
  const a=project(r.ref),b=project(r.est)
  line(g,[a,b],pink,2,[5,4])
  for(const [p,ink,width] of [[a,gold,7],[b,mint,3]]){
    line(g,[origin,p],ink,width)
    if(Math.hypot(...difference(p,origin))<12)continue
    const angle=Math.atan2(p[1]-origin[1],p[0]-origin[0])
    for(const v of [-.48,.48])line(g,[p,[p[0]-11*Math.cos(angle+v),p[1]-11*Math.sin(angle+v)]],ink,width)
  }
  dot(g,...origin,4,'white')
}
const vectors=el('vectors')
vectors.onpointerdown=e=>{vectors.setPointerCapture(e.pointerId);vectorDrag=[e.clientX,e.clientY,vectorYaw,vectorPitch]}
vectors.onlostpointercapture=()=>vectorDrag=null
vectors.onpointermove=e=>{
  if(!vectorDrag)return
  vectorYaw=vectorDrag[2]+(e.clientX-vectorDrag[0])*.012
  vectorPitch=Math.min(1.57,Math.max(-1.57,vectorDrag[3]+(e.clientY-vectorDrag[1])*.012))
  vectorPlot(pairValues(...pairKey.split('|'),frame))
}
vectors.ondblclick=()=>{vectorYaw=-.42;vectorPitch=.72;draw()}
new ResizeObserver(()=>{if(data&&panel==='matrix')draw()}).observe(vectors)
