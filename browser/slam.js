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
  el('publicTools').hidden=!datasets[demoName]
  if(datasets[demoName])set('publicInfo',demoName==='v102'
    ?'10 ms 近邻 · 807 条估计去重后 803 条，匹配 '+data.time.length+' 帧 · 初始定位到配准后峰值'
    :'按帧号配对 · 名义 10 Hz · 初始视角 XZ · 初始定位到配准后峰值')
  el('slamTools').hidden=true
  el('residualPanel').hidden=true
  el('driftPanel').hidden=true
  if(data.ids.length!==1||formationReady())return
  const mode=fits.sim3?'sim3':fits.shared?'shared':fits['individual:'+id]?'individual':''
  const tf=mode&&fits[mode==='individual'?'individual:'+id:mode]
  const tracks=data.tracks[id]
  const ref=tracks.map(pair=>pair[0]),raw=tracks.map(pair=>pair[1])
  const aligned=tf?raw.map(p=>p&&tf.r.map((row,j)=>
    (row.x*p[0]+row.y*p[1]+row.z*p[2])*(tf.scale??1)+tf.t[['x','y','z'][j]])):null
  const p95=data.summary.metrics[(mode||'raw')+':'+id].p95
  const limit=Math.max(.001,p95||0)
  const showFit=demoName==='slam'||!!datasets[demoName]
  slamView={id,ref,raw,aligned,mode,limit,heat:showFit,split:showFit&&!!tf}
  if(datasets[demoName]&&tf){
    metric.value=mode+':'+id
    for(let i=1;i<tracks.length;i++)if(sample(metric.value,i)>sample(metric.value,frame))frame=i
  }
  el('residualPanel').hidden=false
  const windows=Object.keys(data.travel)
  el('driftPanel').hidden=!windows.length
  const pick=el('driftWindow')
  pick.replaceChildren(...windows.map(k=>new Option('最近 '+k+' 个间隔',k)))
  if(windows.length)pick.value=windows.includes('20')?'20':windows.at(-1)
  const options=el('residualMode')
  options.replaceChildren()
  for(const name of Object.keys(data.residuals)){
    if(name==='raw'||fits[name==='individual'?'individual:'+id:name])
      options.add(new Option(labels[name],name))
  }
  options.value=mode||'raw'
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
  if(!slamView.split){following=false;perspective=false;zoom=1}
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
  if(!w||!h)return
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
      const view=frameTracks([v.ref,est],slamBounds(v.ref,est).mid,...(v.angle||[yaw,pitch]))
      const mid=view.origin,scale=view.scale(W-42,H-101)*zoom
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

// Cache the traces. The playhead and readouts are the only per-frame layers.
function plotBands(id,bands,colors){
  const [g,w,h]=canvas(id),left=36,right=w-82,step=(h-24)/bands.length
  if(right<=left||h<25)return
  const x=i=>left+(right-left)*seconds[i]/(seconds.at(-1)||1)
  const cache=slamView.charts??={}
  let chart=cache[id]
  if(!chart||chart.w!==w||chart.h!==h||chart.source!==bands[0].values){
    const layer=document.createElement('canvas')
    layer.width=w*2;layer.height=h*2
    const ctx=layer.getContext('2d')
    ctx.scale(2,2);ctx.font='12px Consolas,monospace'
    let max=0
    for(const band of bands)for(const v of band.values)if(v!=null)max=Math.max(max,Math.abs(v))
    max=Math.max(.0001,max)
    const y=(i,v)=>(i+.5)*step-(step*.39)*v/max
    bands.forEach(({name,values},k)=>{
      const tone=colors[k],mid=y(k,0)
      ctx.fillStyle=tone;ctx.fillText(name,10,mid+4)
      line(ctx,[[left,mid],[right,mid]],'#3a5369',1,[4,4])
      const points=values.map((v,i)=>v==null?null:[x(i),y(k,v)])
      for(let j=0;j<points.length;j++){
        if(!points[j]){
          ctx.fillStyle='#ab99e429'
          ctx.fillRect(x(j),k*step,Math.max(1,x(Math.min(j+1,points.length-1))-x(j)),step-1)
        }else if(!points[j-1]&&!points[j+1])dot(ctx,...points[j],1.8,tone)
      }
      line(ctx,points,tone,1.6)
    })
    ctx.fillStyle=dim
    ctx.fillText('0 s',left,h-6)
    ctx.textAlign='center'
    ctx.fillText('±'+max.toPrecision(3),(left+right)/2,h-6)
    ctx.textAlign='right';ctx.fillText(fmt(seconds.at(-1),1)+' s',right,h-6)
    chart=cache[id]={w,h,source:bands[0].values,layer,y}
  }
  g.drawImage(chart.layer,0,0,w,h)
  line(g,[[x(frame),0],[x(frame),h-24]],'#deefff99',1)
  bands.forEach(({values},k)=>{
    const value=values[frame]
    g.fillStyle=value==null?dim:colors[k];g.textAlign='right'
    g.fillText(value==null?'—':fmt(value,4),w-9,(k+.5)*step+4)
    if(value!=null)dot(g,x(frame),chart.y(k,value),3,colors[k])
  })
}
function axisSeek(event){
  const span=event.target.clientWidth-118
  if(span<=0)return
  const t=(event.offsetX-36)/span*seconds.at(-1)
  seek(seconds.reduce((best,x,i)=>Math.abs(x-t)<Math.abs(seconds[best]-t)?i:best,0))
}
function drawAxes(){
  const mode=el('residualMode').value,v=slamView
  if(v.axisMode!==mode){
    v.axisMode=mode
    set('orientationNote',data.residuals[mode].some(row=>row[1])?'参考机体系 · °':'无有效姿态，无法计算')
    v.axes=[0,1].map(k=>['X','Y','Z'].map((name,j)=>({
      name,values:data.residuals[mode].map(row=>row[k]?.[j]??null)
    })))
  }
  for(const [k,id] of ['positionPlot','anglePlot'].entries()){
    plotBands(id,v.axes[k],[mint,gold,lilac])
  }
  if(!el('driftPanel').hidden)drawDrift()
}
el('positionPlot').onclick=el('anglePlot').onclick=axisSeek
el('residualMode').onchange=drawAxes
el('axisExport').onclick=()=>{
  const mode=el('residualMode').value
  const lines=data.residuals[mode].map(([p,r],i)=>
    [data.time[i],mode,...(p||Array(3)),...(r||Array(3))].join(','))
  download('residuals.csv','t_ns,mode,dx_m,dy_m,dz_m,rx_deg,ry_deg,rz_deg\n'+lines.join('\n')+'\n')
}

function drawDrift(){
  const v=slamView,k=el('driftWindow').value
  if(v.window!==k){
    v.window=k
    const s=data.summary.alignment.transforms.sim3?.scale
    const percent=gain=>data.travel[k].map(r=>r==null?null:(r*gain-1)*100)
    v.drift=[{name:'原',values:percent(1)}]
    if(s!=null)v.drift.push({name:'校',values:percent(s)})
    const values=v.drift.at(-1).values
    v.driftPeak=values.reduce((best,d,i)=>d!=null&&(best<0||Math.abs(d)>Math.abs(values[best]))?i:best,-1)
    el('driftPeak').disabled=v.driftPeak<0
    set('driftPeak',s==null?'最大绝对偏差':'校正后最大绝对偏差')
    set('driftCount','有效窗口 '+values.filter(value=>value!=null).length+' / '+(values.length-Number(k)))
  }
  const label=value=>value==null?'—':(value>0?'+':'')+fmt(value,2)+'%'
  set('driftRaw','原始 '+label(v.drift[0].values[frame]))
  set('driftFit',v.drift.length>1?'Sim(3) 校正后 '+label(v.drift[1].values[frame]):'')
  plotBands('driftPlot',v.drift,[gold,mint])
}
el('driftPlot').onclick=axisSeek
el('driftPeak').onclick=()=>seek(slamView.driftPeak)
el('driftWindow').onchange=drawDrift
el('driftCsv').onclick=()=>{
  const {window:k,drift}=slamView
  const header='start_ns,end_ns,intervals,raw_pct'+(drift.length>1?',sim3_pct':'')
  const rows=data.time.map((t,i)=>[data.time[i-Number(k)],t,k,...drift.map(d=>d.values[i])].join(','))
  download('scale.csv',[header,...rows.slice(Number(k))].join('\n')+'\n')
}
