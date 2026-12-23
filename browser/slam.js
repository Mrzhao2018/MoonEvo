// Synthetic poses only. The fit and all APE values come from MoonBit.
function slamExample(){
  const ref=[],est=[],a=.42,c=Math.cos(a),s=Math.sin(a)
  for(let i=0;i<=480;i++){
    const t=i/20,u=t*Math.PI/12
    const bump=t>12&&t<18?Math.sin((t-12)*Math.PI/6)**2:0
    const x=5*Math.cos(u),y=3*Math.sin(u)+.75*Math.sin(2*u),z=.8*Math.sin(2*u)
    const yaw=Math.atan2(3*Math.cos(u)+1.5*Math.cos(2*u),-5*Math.sin(u))
    const row=(p,h,r=0,b=0)=>{
      const cy=Math.cos(h/2),sy=Math.sin(h/2),cr=Math.cos(r/2),sr=Math.sin(r/2),cp=Math.cos(b/2),sp=Math.sin(b/2)
      return [t,...p,sr*cp*cy-cr*sp*sy,cr*sp*cy+sr*cp*sy,cr*cp*sy-sr*sp*cy,cr*cp*cy+sr*sp*sy].join(' ')
    }
    ref.push(row([x,y,z],yaw))
    const X=x-.55*bump,Y=y-1.1*bump
    est.push(row([1.25*(c*X-s*Y)+1.9,1.25*(s*X+c*Y)-1,1.25*(z+.43*bump)+.55],
      yaw+a+.18*bump,.08*bump*Math.sin(u*4),-.1*bump))
  }
  return {demo:'',format:'tum',alignment:'sim3',rotation:'yes',reference:ref.join('\n'),estimate:est.join('\n')}
}

let slamView=null
function setupSlam(){
  const id=data.ids[0],fits=data.summary.alignment.transforms
  slamView=null
  el('scene').classList.remove('split')
  el('slamTools').hidden=true
  if(data.ids.length!==1||formationReady())return
  const mode=fits.sim3?'sim3':fits.shared?'shared':fits['individual:'+id]?'individual':''
  const tf=mode&&fits[mode==='individual'?'individual:'+id:mode]
  const tracks=data.tracks[id]
  const ref=tracks.map(pair=>pair[0]),raw=tracks.map(pair=>pair[1])
  const aligned=tf?raw.map(p=>p&&tf.r.map((row,j)=>
    (row.x*p[0]+row.y*p[1]+row.z*p[2])*(tf.scale??1)+tf.t[['x','y','z'][j]])):null
  const p95=data.summary.metrics[(mode||'raw')+':'+id].p95
  const limit=Math.max(.001,p95||0)
  slamView={id,ref,raw,aligned,mode,limit,heat:demoName==='slam',split:demoName==='slam'}
  el('splitFit').disabled=!tf
  el('slamTools').hidden=false
  syncSlam()
}
function syncSlam(){
  const {split,mode}=slamView
  el('scene').classList.toggle('split',split)
  el('splitFit').setAttribute('aria-pressed',split)
  set('fitNote',!mode?'无可用配准':split?'同步旋转与缩放 · 各自取景':'拖动旋转 · 滚轮缩放')
  const {heat,limit}=slamView
  el('heatPath').setAttribute('aria-pressed',heat)
  el('heatKey').hidden=!heat
  set('heatMax','≥ '+limit.toPrecision(3)+' m')
  if(heat)set('fitNote',(mode?'配准后':'原始')+' P95 封顶（最低 1 mm） · 灰色无值 · 点轨迹跳转')
  if(split||heat)el('legend').lastElementChild.textContent=heat?'━ 位置误差 / m':'━ 估计位置'
}
el('splitFit').onclick=()=>{
  slamView.split=!slamView.split
  if(!slamView.split)resetView()
  syncSlam();draw()
}

function slamBounds(ref,est){
  const lo=[Infinity,Infinity,Infinity],hi=lo.map(()=>-Infinity)
  for(const track of [ref,est])for(const p of track)if(p)for(let i=0;i<3;i++){
    lo[i]=Math.min(lo[i],p[i]);hi[i]=Math.max(hi[i],p[i])
  }
  const mid=lo.map((v,i)=>(v+hi[i])/2)
  let size=.001
  for(const track of [ref,est])for(const p of track)if(p)size=Math.max(size,Math.hypot(...p.map((v,j)=>v-mid[j])))
  return {mid,size}
}
function drawSplit(){
  const [g,w,h]=canvas('map'),v=slamView
  const vertical=w<540,W=vertical?w:w/2,H=vertical?h/2:h
  const key=[w,h,yaw,pitch,zoom,v.heat].join('/')
  if(v.key!==key){
    v.key=key
    const layer=document.createElement('canvas')
    layer.width=w*2;layer.height=h*2
    const ctx=layer.getContext('2d')
    ctx.scale(2,2)
    v.views=[v.raw,v.aligned].map((est,i)=>{
      const left=vertical?0:i*W,top=vertical?i*H:0
      const {mid,size}=slamBounds(v.ref,est)
      const scale=.45*Math.min(W,H-66)*zoom/size
      const project=p=>{
        if(!p)return null
        const x=p[0]-mid[0],y=p[1]-mid[1],z=p[2]-mid[2]
        return [W/2+scale*(x*Math.cos(yaw)-y*Math.sin(yaw)),H/2+9-scale*((x*Math.sin(yaw)+y*Math.cos(yaw))*Math.sin(pitch)+z*Math.cos(pitch))]
      }
      const tracks=[v.ref.map(project),est.map(project)]
      const metric=(i?v.mode:'raw')+':'+v.id
      ctx.save();ctx.translate(left,top)
      ctx.fillStyle=i?'#0b202c':'#0c1929';ctx.fillRect(2,2,W-4,H-4)
      ctx.font='bold 13px system-ui';ctx.fillStyle=i?mint:'#dce8f6'
      ctx.fillText(i?(v.mode==='sim3'?'02   Sim(3) 校正':'02   SE(3) 配准'):'01   原始轨迹',14,23)
      ctx.font='12px Consolas,monospace';ctx.fillStyle='#dfeaff'
      ctx.fillText('RMSE  '+fmt(data.summary.metrics[metric].rmse,4)+' m',14,41)
      ctx.beginPath();ctx.rect(4,48,W-8,H-75);ctx.clip()
      for(let j=0;j<W;j+=36)line(ctx,[[j,48],[j,H]],'#203548',.6)
      for(let j=48;j<H;j+=36)line(ctx,[[0,j],[W,j]],'#203548',.6)
      line(ctx,tracks[0],gold,1.9,[5,4])
      if(v.heat)colorPath(ctx,tracks[1],metric)
      else line(ctx,tracks[1],mint,1.8)
      ctx.restore()
      return {tracks,left,top,metric,W,H}
    })
    v.layer=layer
  }
  g.drawImage(v.layer,0,0,w,h)
  for(const {tracks,left,top,metric} of v.views){
    g.save();g.translate(left,top)
    const d=sample(metric)
    g.fillStyle=dim;g.fillText(d==null?'当前无有效配对':'当前误差  '+fmt(d,4)+' m',14,H-10)
    g.beginPath();g.rect(4,48,W-8,H-75);g.clip()
    const [a,b]=tracks.map(t=>t[frame])
    if(a&&b&&d!=null)line(g,[a,b],coral,2,[4,3])
    if(a)dot(g,...a,7,gold)
    if(b){dot(g,...b,7,'#081420');dot(g,...b,4,mint)}
    g.restore()
  }
  set('scale',fmt(zoom,1)+'×')
}

// The same absolute metre scale is used on both sides. Cap outliers at P95.
const heatPalette=Array.from({length:65},(_,i)=>{
  const mid=[255,207,102],a=i<32?[64,232,219]:mid,b=i<32?mid:[255,88,124]
  const t=i<32?i/32:(i-32)/32
  return 'rgb('+a.map((v,k)=>Math.round(v+(b[k]-v)*t)).join(',')+')'
})
function colorPath(g,xy,key){
  const values=data.series.get(key)
  g.save();g.lineCap='round'
  for(let i=0;i<xy.length;i++){
    const p=xy[i],q=xy[i-1]
    if(!p)continue
    const d=values[i]?.value
    const tone=d==null?'#718598':heatPalette[Math.min(64,Math.round(d/slamView.limit*64))]
    if(q)line(g,[q,p],tone,2.7)
    else dot(g,...p,1.7,tone)
  }
  g.restore()
}
el('heatPath').onclick=()=>{
  slamView.heat=!slamView.heat
  if(!slamView.heat&&!slamView.split)resetView()
  syncSlam();scene()
}
let pressPoint=null
map.addEventListener('pointerdown',e=>{pressPoint=[e.clientX,e.clientY]})
map.addEventListener('click',e=>{
  if(panel!=='path'||!slamView||!pressPoint||Math.hypot(e.clientX-pressPoint[0],e.clientY-pressPoint[1])>4)return
  let nearest=-1,best=14
  const views=slamView.split?slamView.views:[{tracks:[null,slamView.xy],left:0,top:0,W:map.clientWidth,H:map.clientHeight}]
  for(const {tracks,left,top,W,H} of views){
    const x=e.offsetX-left,y=e.offsetY-top
    if(x<0||x>W||y<0||y>H||slamView.split&&(y<48||y>H-27))continue
    tracks[1]?.forEach((p,i)=>{
      if(!p)return
      const d=Math.hypot(p[0]-x,p[1]-y)
      if(d<best){best=d;nearest=i}
    })
  }
  if(nearest>=0)seek(nearest)
})
