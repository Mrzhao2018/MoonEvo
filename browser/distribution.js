// The worker supplies section scores, quartiles and CDF frame order per metric.
function renderRaceStatistics({segments,max_rmse:max,quartiles,orders,peak_value}){
  const {m,unit}=race
  const moving=segments[0].unit==='m'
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
    const at=segments.findLastIndex(s=>s.first!=null&&s.first<=race.i),s=segments[at]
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
  race.orders=orders.map(order=>order??m.common_indices)
  race.quartiles=quartiles
  race.cdfMax=peak_value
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
  if(!race?.orders||workspace!=='race'||!el('cdfPlot').clientWidth)return
  const {orders,quartiles,m,unit,cdfMax:max}=race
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
    orders.forEach((a,j)=>{
      const color=racePalette[j+1]
      if(cdf){
        const pts=[[left,bottom]]
        a.forEach((frame,i)=>{
          const u=x(m.runs[j].values[frame])
          pts.push([u,y(i/a.length)],[u,y((i+1)/a.length)])
        })
        pts.push([end,y(1)])
        line(g,pts,color,2)
        dot(g,x(quartiles[j][2]),y(.5),3.8,color)
      }else{
        const [min,q1,median,q3,max]=quartiles[j].map(x)
        const cy=y(1-(j+.5)/orders.length)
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
