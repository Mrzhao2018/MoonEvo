// All three tracks use one fixed world scale. Only the camera and the playhead
// change during playback. Display smoothing never feeds back into the metrics.
const miluvPlot=(()=>{
  const colors=['#f0f6ff','#ffb25e','#47ecd2']
  function surface(id){
    const canvas=el(id),g=canvas.getContext('2d')
    const w=canvas.clientWidth,h=canvas.clientHeight,r=Math.min(3,devicePixelRatio||1)
    if(canvas.width!==Math.round(w*r)||canvas.height!==Math.round(h*r)){
      canvas.width=Math.round(w*r);canvas.height=Math.round(h*r)
    }
    g.setTransform(r,0,0,r,0,0);g.clearRect(0,0,w,h)
    g.lineCap='round';g.lineJoin='round';g.textBaseline='middle';g.textAlign='center'
    return {w,h,g}
  }
  function path(g,points,color,size=1,dash=[]){
    g.beginPath()
    for(const [x,y] of points)g.lineTo(x,y)
    g.setLineDash(dash);g.lineWidth=size;g.strokeStyle=color;g.stroke();g.setLineDash([])
  }
  function circle(g,[x,y],r,ink){
    g.beginPath();g.arc(x,y,r,0,2*Math.PI);g.fillStyle=ink;g.fill()
  }
  function marker(g,[x,y],type,r){
    const ink=colors[type]
    g.save();g.translate(x,y)
    g.strokeStyle='#081224';g.lineWidth=1.5;g.fillStyle=ink
    if(type===0){
      g.beginPath();g.arc(0,0,r,0,2*Math.PI);g.fill();g.stroke()
      circle(g,[0,0],r/2,'#294865')
    }else{
      if(type===1)g.rotate(Math.PI/4)
      g.beginPath();g.roundRect(-r,-r,r*2,r*2,1.6);g.fill();g.stroke()
    }
    g.restore()
  }
  // Symmetric glyphs indicate body centres only. This sample has no attitudes.
  function aircraft(g,[x,y],active,flat,small){
    g.save()
    g.translate(x,y)
    const r=small ? .76 : 1
    g.scale(r,r*(flat?1:.67))
    const ink=active?'#ffffff':'#b5d7f5'
    for(const a of [-1,1])for(const b of [-1,1]){
      const rotor=[a*10,b*10]
      path(g,[[0,0],rotor],'#0a1727',4)
      path(g,[[0,0],rotor],ink,1.6)
      g.beginPath();g.arc(...rotor,5.7,0,2*Math.PI)
      g.fillStyle='#92d4f43b';g.fill()
      g.strokeStyle=ink;g.lineWidth=1.25;g.stroke()
    }
    g.restore()
  }
  // The inset uses world axes, so it is independent of camera rotation.
  // Its radius is fixed across the entire selected series.
  function inset(g,planes,index,selected,max,h){
    const [i,j]=selected,tracks=planes.map(p=>p[index])
    const origin=tracks[0][i]
    g.save()
    g.translate(100,h/2+3)
    g.beginPath();g.roundRect(-82,-92,164,184,12)
    g.fillStyle='#0a1628ef';g.fill();g.strokeStyle='#38516c';g.lineWidth=1;g.stroke()
    g.font='600 12px "Segoe UI","Microsoft Yahei UI",sans-serif'
    g.fillStyle='#dcecff'
    if(j!==undefined){
      g.fillText((i+1)+' ↔ '+(j+1)+'    三维距离',0,-66)
      for(const [n,t] of tracks.entries()){
        const distance=Math.hypot(...t[i].map((v,k)=>v-t[j][k]))
        const y=-28+n*42
        marker(g,[-63,y],n,4)
        g.fillStyle=colors[n];g.textAlign='left'
        g.fillText(['动捕','独立','协同'][n],-49,y)
        g.font='600 15px Consolas,monospace';g.textAlign='right'
        g.fillText(distance.toFixed(3)+' m',67,y)
        g.font='12px "Microsoft Yahei UI",sans-serif'
      }
    }else{
      g.fillText((i+1)+' 号机 · 水平偏差',0,-74)
      for(const r of [27,54]){
        g.beginPath();g.arc(0,-6,r,0,2*Math.PI)
        g.strokeStyle='#446484';g.stroke()
      }
      path(g,[[-58,-6],[58,-6]],'#537593')
      path(g,[[0,-60],[0,48]],'#537593')
      g.fillStyle='#a9c3dd';g.font='11px Consolas,monospace'
      g.fillText('X',66,-6);g.fillText('Y',8,-49)
      g.fillText(Math.round(max*100)+'cm',51,-54)
      for(const n of [1,2]){
        const p=tracks[n][i],q=[(p[0]-origin[0])*54/max,-6-(p[1]-origin[1])*54/max]
        path(g,[[0,-6],q],colors[n],2)
        marker(g,q,n,4.5)
      }
      marker(g,[0,-6],0,4.5)
      const dz=(tracks[1][i][2]-origin[2])*100
      g.font='12px "Microsoft Yahei UI",sans-serif';g.fillStyle='#c6daee'
      g.fillText('高度偏差  '+(dz>0?'+':'')+dz.toFixed(2)+' cm',0,70)
    }
    g.restore()
  }
  function map(d,state,selected,fraction,max){
    const {w,h,g}=surface('miluvMap')
    const {angle,flat,index,trails}=state
    const c=Math.cos(angle),s=Math.sin(angle),k=flat?1:.57,z=flat?0:Math.sqrt(1-k*k)
    const reserve=state.detail&&w>=650?164:0
    const scale=Math.min((w-reserve-42)/(flat?5:6.25),(h-90)/(flat?5:3.95))
    const project=([a,b,height])=>[(w+reserve)/2+(c*a-s*b)*scale,h/2+4-((s*a+c*b)*k+(height-1.12)*z)*scale]
    const floor=([a,b])=>project([a,b,0])
    const planes=[d.truth,...d.tracks]
    const current=planes.map(track=>track[index].map((p,i)=>{
      const next=track[Math.min(track.length-1,index+1)][i]
      return project(p.map((v,j)=>v+(next[j]-v)*fraction))
    }))
    g.save()
    const box=[[-2.5,-2.5],[2.5,-2.5],[2.5,2.5],[-2.5,2.5],[-2.5,-2.5]]
    g.beginPath()
    for(const corner of box)g.lineTo(...floor(corner))
    g.fillStyle='#448ce40d';g.fill()
    for(let j=-12;j<=12;j++){
      const ink=j===0?'#638db782':j%2===0?'#6c95ba38':'#6496bf19'
      for(const flip of [true,false])path(g,[-6,6].map(t=>floor(flip?[j/2,t]:[t,j/2])),ink)
    }
    path(g,box.map(floor),'#6cace99c',1.2)
    for(const p of box.slice(0,4)){
      circle(g,floor(p),2.3,'#72b6da')
      if(!flat)path(g,[floor(p),project([...p,1.9])],'#85c0ff47',1,[3,5])
    }
    const fade=g.createLinearGradient(0,0,0,h)
    for(const [p,a] of [[0,0],[.22,1],[.79,1],[1,.08]])fade.addColorStop(p,'rgba(0,0,0,'+a+')')
    g.globalCompositeOperation='destination-in';g.fillStyle=fade;g.fillRect(0,0,w,h)
    g.globalCompositeOperation='source-over'
    if(trails){
      // Light context for the complete flight behind eight seconds of history.
      for(let i=0;i<3;i++){
        const focus=selected.includes(i)
        path(g,d.truth.map(row=>project(row[i])),focus?'#c9e6ff66':'#b2cde035',1.2,[3,5])
        for(const [t,track] of planes.entries()){
          const tail=track.slice(Math.max(0,index-80),index+1).map(row=>project(row[i]))
          tail.push(current[t][i])
          const gradient=g.createLinearGradient(...tail[0],...tail.at(-1))
          gradient.addColorStop(0,colors[t]+'36');gradient.addColorStop(1,colors[t]+(focus?'ef':'ab'))
          path(g,tail,gradient,t===0?1.4:focus?2.4:1.8,t===1?[5,3]:[])
        }
      }
    }
    // Pair mode compares the two endpoints of each measured separation.
    if(selected.length===2){
      for(const [j,xy] of current.entries())path(g,selected.map(i=>xy[i]),colors[j]+'c0',1.8,j===0?[3,4]:[])
    }else{
      path(g,[...current[0],current[0][0]],'#cce2ff5c',1.2,[5,5])
    }
    for(const [i,p] of current[0].entries()){
      const focus=selected.includes(i)
      const [x,y]=p
      if(!flat){
        const foot=[x,y+d.truth[index][i][2]*scale*z]
        path(g,[p,foot],'#b9e0ffb8',1,[3,4])
        g.save();g.translate(...foot);g.scale(1,k)
        const shadow=g.createRadialGradient(0,0,1,0,0,28)
        shadow.addColorStop(0,focus?'#69cee09c':'#7ebbee77');shadow.addColorStop(1,'#62baff00')
        circle(g,[0,0],28,shadow)
        g.beginPath();g.arc(0,0,13,0,Math.PI*2);g.strokeStyle='#98e5f0b8';g.stroke()
        g.restore()
      }
      if(focus){
        g.beginPath();g.ellipse(x,y,24,flat?24:16,0,0,Math.PI*2)
        g.strokeStyle='#d0eaff70';g.lineWidth=1.2;g.stroke()
      }
      aircraft(g,p,focus,flat,w<480)
      for(const j of [1,2]){
        path(g,[p,current[j][i]],colors[j],focus?2:1.2)
        const q=current[j][i]
        if(focus){
          const halo=g.createRadialGradient(...q,2,...q,21)
          halo.addColorStop(0,colors[j]+'52');halo.addColorStop(1,colors[j]+'00')
          circle(g,q,21,halo)
        }
        marker(g,q,j,focus?5.5:4.5)
      }
      marker(g,p,0,focus?6:5)
    }
    g.restore()
    // Use a stable screen offset per ID, even where projected paths cross.
    const hit=[]
    for(const [i,[x,y]] of current[0].entries()){
      const active=selected.includes(i),width=w<480?38:52
      const [dx,dy]=w<480?[[-15,-28],[-27,26],[18,26]][i]:[i===2?18:-12,i===2?36:-36]
      const cx=Math.max(width/2+4,Math.min(w-width/2-4,x+dx))
      const cy=Math.max(53,Math.min(h-51,y+dy))
      path(g,[[x,y+Math.sign(dy)*12],[cx,cy]],'#c3def377')
      g.beginPath();g.roundRect(cx-width/2,cy-11,width,22,6)
      g.fillStyle=active?'#eef7ff':'#101e32ed';g.fill()
      g.strokeStyle=active?'#fff':'#65899f';g.stroke()
      g.font='600 12px "Segoe UI","Microsoft Yahei UI",sans-serif'
      g.fillStyle=active?'#0c223a':'#e2efff'
      g.fillText((i+1)+' 号'+(w<480?'':'机'),cx,cy+.5)
      hit.push({x,y,cx,cy})
    }
    if(w>=480){
      const origin=[38+reserve,h-78]
      g.font='11px Consolas,monospace'
      for(const [name,dx,dy,ink] of [['X',c,s*k,'#ffad9a'],['Y',-s,c*k,'#61e0c7'],['Z',0,z,'#85bdff']]){
        if(!dx&&!dy)continue
        path(g,[origin,[origin[0]+21*dx,origin[1]-21*dy]],ink,1.5)
        g.fillStyle=ink;g.fillText(name,origin[0]+31*dx,origin[1]-31*dy)
      }
      const y=h-64
      path(g,[[w-25-scale,y-4],[w-25-scale,y],[w-25,y],[w-25,y-4]],'#a0b7ca')
      g.fillStyle='#c1d6e9';g.fillText('1 m',w-25-scale/2,y-10)
    }
    if(state.detail)inset(g,planes,index,selected,max,h)
    return hit
  }
  function chart(times,series,index,max){
    const {g,w,h}=surface('miluvChart')
    const top=14,bottom=h-21,left=33,right=w-20
    const xy=(i,v)=>[left+(right-left)*i/(times.length-1),bottom-v/max*(bottom-top)]
    g.font='11px Consolas,monospace';g.fillStyle='#a2bdd2'
    for(const v of [0,max/2,max]){
      const y=xy(0,v)[1]
      path(g,[[left,y],[right,y]],'#698ca64a',1,v?[3,4]:[])
      g.fillText(String(+(v*100).toFixed(1)),14,y)
    }
    for(const i of w>570?[0,40,80,120,160,200,240,279]:[0,80,160,220,279]){
      g.fillText(times[i]+'s',xy(i,0)[0],h-6)
    }
    for(const [j,values] of series.entries()){
      const color=colors[j+1],points=values.map((v,i)=>xy(i,v))
      const grad=g.createLinearGradient(0,top,0,bottom)
      grad.addColorStop(0,color+'48');grad.addColorStop(1,color+'05')
      path(g,points,color,1.7)
      g.lineTo(right,bottom);g.lineTo(left,bottom);g.fillStyle=grad;g.fill()
    }
    const x=xy(index,0)[0]
    path(g,[[x,6],[x,bottom]],'#ebf5ffbc',1.2)
    for(const [j,values] of series.entries())marker(g,xy(index,values[index]),j+1,4.5)
    return x=>Math.round(Math.max(0,Math.min(1,(x-left)/(right-left)))*(times.length-1))
  }
  return {map,chart}
})()
