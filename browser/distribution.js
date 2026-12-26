// Distributions and section scores use the same per-metric intersection as the core.
function raceStatistics(){
  const {tracks,m,n,unit}=race
  const distance=[0]
  for(let i=1;i<n;i++){
    const d=Math.hypot(...tracks[0][i].map((x,j)=>x-tracks[0][i-1][j]))
    distance.push(distance[i-1]+d)
  }
  const moving=distance.at(-1)>1e-9
  const length=moving?distance.at(-1):n
  const bins=Math.min(n,6)
  const bin=i=>Math.min(bins-1,Math.floor((moving?distance[i]:i)*bins/length))
  const segments=Array.from({length:bins},(_,k)=>({
    start:k*length/bins,end:(k+1)*length/bins,unit:moving?'m':'frames',
    first:null,count:0,peak:null,max:-1,rmse:m.runs.map(()=>0)
  }))
  for(let i=0;i<n;i++)segments[bin(i)].first??=i
  for(const i of m.common_indices){
    const s=segments[bin(i)]
    s.count++
    m.runs.forEach((r,j)=>{
      const v=r.values[i]
      s.rmse[j]=Math.hypot(s.rmse[j],v)
      if(v>s.max){s.max=v;s.peak=i}
    })
  }
  let max=0
  for(const s of segments)s.rmse=s.rmse.map(v=>{
    if(!s.count){s.max=null;return null}
    const score=v/Math.sqrt(s.count)
    max=Math.max(max,score)
    return score
  })
  set('segCaption',moving?'按参考里程 · 点击定位段内峰值':'按参考帧 · 点击定位段内峰值')
  const holder=el('raceSections')
  holder.replaceChildren()
  const sectionButtons=segments.map((s,i)=>{
    const b=part(holder,'button','')
    const label=fmt(s.start,1)+'–'+fmt(s.end,1)+(moving?' m':' 帧')
    b.title=label+' · '+s.count+' 个共同样本'
    part(b,'small',String(i+1).padStart(2,'0'))
    s.rmse.forEach((score,j)=>{
      const bar=part(b,'i','')
      bar.style.width=(score==null?0:Math.max(2,score/(max||1)*100))+'%'
      bar.style.background=racePalette[j+1]
    })
    b.disabled=s.peak==null
    b.onclick=()=>raceJump(s.peak)
    return b
  })
  race.segments=segments
  race.sectionUpdate=()=>{
    const at=bin(race.i),s=segments[at]
    sectionButtons.forEach((b,j)=>b.setAttribute('aria-pressed',at===j))
    const label=moving?fmt(s.start,1)+'–'+fmt(s.end,1)+' m':'帧段 '+(at+1)
    const detail=el('raceSectionText')
    detail.replaceChildren()
    part(detail,'span',label+' · '+s.count+' 样本')
    s.rmse.forEach((v,j)=>{
      const item=part(detail,'span',m.runs[j].label+' '+fmt(v,3)+' '+unit)
      item.style.color=racePalette[j+1]
    })
  }
  race.sorted=m.runs.map(s=>m.common_indices.map(i=>s.values[i]).sort((a,b)=>a-b))
  race.quartiles=race.sorted.map(a=>{
    if(!a.length)return null
    return [0,.25,.5,.75,1].map(f=>{
      const x=(a.length-1)*f,i=Math.floor(x)
      return a[i]+(x-i)*(a[Math.ceil(x)]-a[i])
    })
  })
  set('distLabel',raceNames[raceMetric.value]+' · '+unit+'  /  '+m.common_indices.length+' 共同样本')
  const box=el('quantiles')
  box.replaceChildren()
  race.quartiles.forEach((q,j)=>{
    const row=part(box,'div','')
    row.style.color=racePalette[j+1]
    row.textContent=m.runs[j].label+'　'+(q?q.map(x=>fmt(x,4)).join('  /  '):'无共同样本')
  })
}
function distributionPlots(){
  if(!race?.sorted||workspace!=='race'||!el('cdfPlot').clientWidth)return
  const {sorted,quartiles,m,unit}=race
  const max=Math.max(0,...sorted.map(a=>a.at(-1)||0))
  const cap=max>1e-10?max*1.06:1
  for(const id of ['cdfPlot','boxPlot']){
    const [g,w,h]=canvas(id)
    const cdf=id==='cdfPlot',left=cdf?44:20,end=w-18,bottom=h-27
    const x=v=>left+(end-left)*v/cap
    const y=f=>bottom-f*(bottom-14)
    g.fillStyle='#a5bdd5'
    if(!m.common_indices.length){g.fillText('当前指标无共同样本',22,56);continue}
    const intervals=w<460?3:5
    for(let i=0;i<=intervals;i++){
      const v=cap*i/intervals,u=x(v)
      line(g,[[u,10],[u,bottom]],'#24364b',1)
      g.textAlign=i===intervals?'right':'center'
      g.fillText(fmt(v,cap<.1?4:2),u,h-7)
    }
    if(cdf)for(let i=0;i<=4;i++){
      line(g,[[left,y(i/4)],[end,y(i/4)]],'#24364b',1)
      g.textAlign='right';g.fillText(i*25+'%',left-6,y(i/4)+4)
    }
    sorted.forEach((a,j)=>{
      const color=racePalette[j+1]
      if(cdf){
        const pts=[[left,bottom]]
        a.forEach((v,i)=>pts.push([x(v),y(i/a.length)],[x(v),y((i+1)/a.length)]))
        pts.push([end,y(1)])
        line(g,pts,color,2)
        dot(g,x(quartiles[j][2]),y(.5),3.8,color)
      }else{
        const [min,q1,median,q3,max]=quartiles[j].map(x)
        const cy=y(1-(j+.5)/sorted.length)
        line(g,[[min,cy],[max,cy]],color,1.3)
        g.fillStyle=color+'44';g.strokeStyle=color;g.lineWidth=1.5
        g.fillRect(q1,cy-11,q3-q1,22);g.strokeRect(q1,cy-11,q3-q1,22)
        for(const pos of [min,max,median])line(g,[[pos,cy-9],[pos,cy+9]],pos===median?'white':color,2)
        g.textAlign='left';g.fillStyle=color
        g.fillText(m.runs[j].label+'  ·  '+fmt(quartiles[j][2],4)+' '+unit,left,cy-17,end-left)
      }
    })
  }
}
new ResizeObserver(distributionPlots).observe(el('cdfPlot'))
