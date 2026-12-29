// The x axis uses the complete 10 Hz acquisition grid, including excluded frames.
function miluvTimeline(canvas,rows,axis,series,events,cursor,extent,limit,member){
  const g=canvas.getContext('2d'),w=canvas.clientWidth,h=canvas.clientHeight
  const ratio=Math.min(3,devicePixelRatio||1)
  if(canvas.width!==Math.round(w*ratio))canvas.width=Math.round(w*ratio)
  if(canvas.height!==Math.round(h*ratio))canvas.height=Math.round(h*ratio)
  g.setTransform(ratio,0,0,ratio,0,0);g.clearRect(0,0,w,h)
  const [lo,hi]=extent,left=39,right=w-22,bottom=h-32
  const x=i=>left+(i-lo)*(right-left)/(hi-lo)
  const y=v=>bottom-Math.min(1,v/limit)*(bottom-11)
  g.font='11px Consolas,monospace';g.textBaseline='middle';g.textAlign='right'
  for(const v of series?[0,limit/2,limit]:[0,2,5]){
    g.fillStyle='#34516b';g.fillRect(left,y(v),right-left,1)
    g.fillStyle='#b5c9dc';g.fillText(String(+((series?100:1)*v).toFixed(1)),left-6,y(v))
  }
  g.textAlign='center'
  const divisions=Math.max(3,Math.min(9,Math.floor((right-left)/72)))
  for(let j=0;j<=divisions;j++){
    const i=lo+Math.round(j*(hi-lo)/divisions)
    g.fillStyle='#a6bfd7';g.fillText(rows[3*i][0].toFixed(1)+'s',x(i),h-6)
  }
  const step=(right-left)/(hi-lo)
  if(series)for(let i=lo;i<=hi;i++)if(axis[i]<0){
    g.fillStyle='#869fbb32';g.fillRect(x(i)-step/2,8,Math.max(1,step),bottom-8)
  }
  if(series)for(const [mode,values] of series.entries()){
    const ink=['#ffb25e','#47ecd2'][mode]
    g.beginPath();g.lineWidth=1.6;g.strokeStyle=g.fillStyle=ink
    for(let i=lo;i<=hi;i++){
      const j=axis[i]
      if(j<0)continue
      const v=values[j]
      if(i===lo||axis[i-1]<0)g.moveTo(x(i),y(v))
      else g.lineTo(x(i),y(v))
      if(v>limit)g.fillRect(x(i)-1.5,4,3,5)
    }
    g.stroke()
    if(axis[cursor]>=0){
      g.beginPath();g.arc(x(cursor),y(values[axis[cursor]]),3.7,0,Math.PI*2);g.fill()
    }
  }
  if(!series){
    g.fillStyle='#79bfffc2'
    for(let i=lo;i<=hi;i++){
      const top=y(rows[i*3+member][2])
      g.fillRect(x(i)-step/2,top,Math.max(1,step),bottom-top)
    }
    g.fillStyle='#ffbd76';g.fillRect(left,y(5),right-left,1)
  }
  for(const k of [4,0,1,2,3]){
    g.fillStyle=['#ffbd76','#c7a2ff','#79bfff','#ff858b','#8393a7'][k]
    for(const i of events[k])if(i>=lo&&i<=hi)
      g.fillRect(x(i)-step/2,bottom+(k===3?10:4),Math.max(2,step),5)
  }
  g.fillStyle='#f3fbff';g.fillRect(x(cursor)-.7,2,1.4,bottom+14)
  return px=>Math.round(lo+(hi-lo)*Math.max(0,Math.min(1,(px-left)/(right-left))))
}
