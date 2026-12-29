// The camera is independent of the current estimates. Display interpolation
// never feeds back into the metrics and stops at missing samples.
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
  const clamp=(x,a,b)=>Math.max(a,Math.min(b,x))
  const font=' "Segoe UI","Microsoft Yahei UI",sans-serif'
  function halo(g,p,r,color){
    const light=g.createRadialGradient(...p,1,...p,r)
    light.addColorStop(0,color);light.addColorStop(1,color.slice(0,7)+'00')
    circle(g,p,r,light)
  }
  function ring(g,p,r,color,width=1){
    g.beginPath();g.arc(...p,r,0,Math.PI*2)
    g.strokeStyle=color;g.lineWidth=width;g.stroke()
  }
  function panel(g,[x,y],w,h,fill,stroke,r=6){
    g.beginPath();g.roundRect(x-w/2,y-h/2,w,h,r)
    g.fillStyle=fill;g.fill();g.strokeStyle=stroke;g.lineWidth=1;g.stroke()
  }
  // Body centres only. The symmetric rotor symbols convey no measured attitude.
  function aircraft(g,[x,y],active,k,small){
    g.save();g.translate(x,y)
    const r=(active?1:.83)*(small ? .78 : 1)
    g.scale(r,r*(.45+.55*k))
    halo(g,[0,0],40,active?'#73caff74':'#accfff3a')
    if(active){
      ring(g,[0,0],28,'#c3edff4d')
      for(let j=0;j<4;j++){
        g.beginPath();g.arc(0,0,28,j*Math.PI/2-.23,j*Math.PI/2+.23)
        g.strokeStyle='#d5f2ff';g.lineWidth=1.6;g.stroke()
      }
    }
    for(const a of [-1,1])for(const b of [-1,1]){
      const rotor=[a*11,b*11],ink=active?'#ffffff':'#c3ddf3'
      path(g,[[0,0],rotor],'#081625',6)
      path(g,[[0,0],rotor],ink,2.7)
      circle(g,rotor,7.5,'#0c1e33')
      circle(g,rotor,6.1,active?'#407396':'#24425c')
      ring(g,rotor,6.1,ink,1.5)
      circle(g,rotor,1.55,ink)
    }
    g.restore()
  }

  // Use the same orthographic scale for all three trajectories. Its extent is
  // independent of the current positions so a bad estimate cannot move the view.
  function camera(d,state,w,h){
    const {flat,angle,detail}=state
    const small=w<480,margin=small?38:48
    const c=Math.cos(angle),s=Math.sin(angle),k=flat?1:Math.sin(state.pitch??.62)
    const z=flat?0:Math.sqrt(1-k*k)
    const anchors=state.anchors&&d.anchors?d.anchors:[]
    const dock=detail?(small ? .70 : 1):0
    const x0=184*dock,x1=w-44 // reserve the right edge for zoom controls
    const cx=(x0+x1)/2+(state.panX||0),cy=h*.49+(state.panY||0)
    const radius=Math.max(2.82,...anchors.map(([x,y])=>Math.hypot(x,y)))
    const height=2*radius*k+(anchors.length?2.2:1.3)*z
    const scale=Math.max(1,Math.min((x1-x0-34)/(2*radius),(h-2*margin-12)/Math.max(2.6,height)))*(state.zoom??1)
    const project=([x,y,alt])=>[cx+(x*c-y*s)*scale,cy-((x*s+y*c)*k+(alt-1)*z)*scale]
    const ground=([x,y])=>project([x,y,0])
    return {w,h,cx,cy,x0,x1,k,z,s,c,scale,anchors,dock,small,margin,project,ground}
  }

  function stage(g,cam){
    const {w,h,scale,ground,z}=cam
    const box=[[-2.5,-2.5],[2.5,-2.5],[2.5,2.5],[-2.5,2.5]]
    g.save()
    path(g,box.map(ground),'#75baf055')
    g.closePath();g.fillStyle='#4287b414';g.fill()
    const step=scale<32?1:.5
    const extent=Math.max(6,Math.min(14,Math.ceil(w/scale)))
    for(let j=-extent;j<=extent;j+=step){
      const ink=j===0?'#80bcde73':Number.isInteger(j)?'#71a5cb45':'#669cc328'
      for(const flip of [true,false])path(g,[-extent,extent].map(t=>ground(flip?[j,t]:[t,j])),ink,j===0?1.1:.8)
    }
    if(scale>=43)for(let i=-5;i<=5;i++)for(let j=-5;j<=5;j++){
      circle(g,ground([i,j]),1.25,'#a9d6fa77')
    }
    for(const [x,y] of box){
      path(g,[[x*.83,y],[x,y],[x,y*.83]].map(ground),'#7cb9e1b8',1.6)
      if(z)path(g,[ground([x,y]),cam.project([x,y,2])],'#91b9d75a',1,[3,6])
    }
    // Fade the grid behind the controls without changing the page background.
    const fade=g.createLinearGradient(0,0,0,h)
    for(const [p,a] of [[0,.06],[.27,1],[.74,1],[1,.05]])fade.addColorStop(p,'rgba(0,0,0,'+a+')')
    g.globalCompositeOperation='destination-in';g.fillStyle=fade;g.fillRect(0,0,w,h)
    g.restore()
  }

  function guides(g,cam){
    const {w,h,x0,margin,small,scale,s,c,k,z}=cam
    g.save()
    const y=h-margin-(small?6:13)
    g.font='11px Consolas,monospace';g.fillStyle='#b8d3e8'
    const unit=[.25,.5,1,2,5].find(u=>u*scale>=(small?28:42))||5
    const width=unit*scale
    path(g,[[w-17-width,y-4],[w-17-width,y],[w-17,y],[w-17,y-4]],'#a8c9df',1.3)
    g.fillText(unit+' m',w-17-width/2,y-11)
    if(!small){
      const o=[x0+38,y-15]
      for(const [key,dx,dy,color] of [['X',c,s*k,'#ffad9a'],['Y',-s,c*k,'#61e0c7'],['Z',0,z,'#85bdff']]){
        if(!dx&&!dy)continue
        path(g,[o,[o[0]+22*dx,o[1]-22*dy]],color,1.7)
        g.fillStyle=color
        const r=key==='Z'?33/z:30
        g.fillText(key,o[0]+r*dx,o[1]-r*dy)
      }
      circle(g,o,2.5,'#d7ebff')
    }
    g.restore()
  }

  function groundMarks(g,cam,world,selected){
    const {k,z,ground,project,anchors,small}=cam
    for(const anchor of anchors){
      const p=project(anchor),foot=ground(anchor)
      if(z){
        path(g,[foot,p],'#77b8ee77',1.2)
        circle(g,foot,2.5,'#83c6ffb3')
      }
      halo(g,p,16,'#549aff77')
      ring(g,p,6,'#9ccfff',1.4)
      circle(g,p,2.4,'#9ccfff')
    }
    if(!z)return
    const feet=world.map(ground)
    path(g,[...feet,feet[0]],'#81c1f03a',1.2)
    g.closePath();g.fillStyle='#65b2ee10';g.fill()
    for(const [i,foot] of feet.entries()){
      const active=selected.includes(i)
      path(g,[project(world[i]),foot],active?'#c6ecffb3':'#9ccbe482',1,[3,4])
      g.save();g.translate(...foot);g.scale(small ? .75 : 1,k*(small ? .75 : 1))
      halo(g,[0,0],34,active?'#36b8ffb0':'#75beec70')
      ring(g,[0,0],15,active?'#86e4ffbd':'#a2e1ff7d')
      circle(g,[0,0],3,active?'#d9fcff':'#b2dfff')
      g.restore()
    }
  }

  function anchorNames(g,cam,occupied){
    const {anchors,project,margin,w,h,x0,small}=cam
    const points=anchors.map(project)
    g.save()
    g.fillStyle='#bbdeff'
    g.font='600 '+(small?10:11)+'px Consolas,monospace'
    for(const [id,[x,y]] of points.entries()){
      if(x<x0||x>w||y<margin||y>h-margin)continue
      const sign=x>cam.cx?1:-1
      for(const [dx,dy] of [[18*sign,-2],[-18*sign,-2],[0,-15],[0,15]]){
        const cx=x+dx,cy=y+dy
        if(cx<x0+10||cx>w-10||cy<margin+6||cy>h-margin-6)continue
        if(points.some(([px,py])=>Math.abs(px-cx)<16&&Math.abs(py-cy)<13))continue
        if(occupied.some(b=>Math.abs(b.cy-cy)<18&&Math.abs(b.cx-cx)<b.width/2+9))continue
        g.fillText('A'+id,cx,cy)
        occupied.push({cx,cy,width:18})
        break
      }
    }
    g.restore()
  }

  // Keep the inset aligned with world XY even when the camera rotates. A short
  // fixed scale shows ordinary deviations; use whole metres above one metre.
  function inset(g,cam,tracks,selected,max,layers){
    const {h,dock}=cam
    const [i,j]=selected,origin=tracks[0][i]
    const [a,b]=tracks.slice(1).map(t=>t[i])
    const radius=Math.max(.25,Math.min(1,max||1),...([a,b].map(p=>Math.hypot(p[0]-origin[0],p[1]-origin[1]))))
    const span=radius>1?Math.ceil(radius):radius
    g.save()
    g.translate(98*dock,h/2)
    g.scale(dock,dock)
    panel(g,[0,0],160,178,'#081629ed','#376289',12)
    g.font='600 12px'+font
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
        g.font='12px'+font
      }
    }else{
      g.fillText((i+1)+' 号机 · 水平偏差',0,-72)
      const o=[0,-4]
      for(const r of [26,52])ring(g,o,r,'#446484')
      path(g,[[-56,-4],[56,-4]],'#537593')
      path(g,[[0,-60],[0,52]],'#537593')
      g.fillStyle='#aac8df';g.font='11px Consolas,monospace'
      g.fillText('X',64,-4);g.fillText('Y',9,-53)
      g.fillText(span>1?span+' m':Math.round(span*100)+' cm',50,-52)
      for(const n of [1,2]){
        if(!layers[n])continue
        const p=tracks[n][i],q=[(p[0]-origin[0])*52/span,-4-(p[1]-origin[1])*52/span]
        path(g,[o,q],colors[n],2)
        marker(g,q,n,4.5)
      }
      marker(g,o,0,3.5)
      const dz=(a[2]-origin[2])*100
      g.font='12px'+font;g.fillStyle='#c6daee'
      g.fillText('垂直偏差  '+(dz>0?'+':'')+dz.toFixed(2)+' cm',0,68)
    }
    g.restore()
  }

  function history(g,d,cam,planes,xy,index,selected,layers){
    const {times}=d
    const draw=(track,i,start,end,ink,size,dash=[])=>{
      const points=[]
      for(let f=start;f<=end;f++){
        if(f>start&&times[f]-times[f-1]>.101){
          path(g,points,ink,size,dash)
          points.length=0
        }
        points.push(cam.project(track[f][i]))
      }
      path(g,points,ink,size,dash)
    }
    // A bounded time horizon prevents long flights from obscuring the team.
    const short=times.length<=350
    for(let i=0;i<3;i++){
      const focus=selected.includes(i)
      if(short||focus)draw(d.truth,i,short?0:Math.max(0,index-105),
        short?times.length-1:Math.min(times.length-1,index+75),focus?'#d5eaff58':'#b2cde033',1.1,[3,5])
      for(const [t,track] of planes.entries()){
        if(!layers[t])continue
        const end=xy[t][i]
        const limit=focus?60:31
        let start=index
        while(start>0&&start>index-limit&&times[start]-times[start-1]<=.101)start--
        const points=track.slice(start,index+1).map(frame=>cam.project(frame[i]))
        points.push(end)
        const ink=g.createLinearGradient(...points[0],...end)
        ink.addColorStop(0,colors[t]+'1c')
        ink.addColorStop(1,colors[t]+(focus?'e9':'7d'))
        path(g,points,ink,t===0?1.35:focus?2.1:1.4,t===1?[5,3]:[])
      }
    }
  }

  // Place the offscreen cue on the actual ray to the estimated point. The
  // printed number is the full 3D deviation, never the clipped screen length.
  function offscreen(g,cam,p,q,type,distance,occupied){
    const {w,h,x0,margin,small}=cam
    const left=x0+11,right=cam.x1-11,top=margin+16,bottom=h-top
    const dx=q[0]-p[0],dy=q[1]-p[1]
    const t=Math.min(dx>0?(right-p[0])/dx:dx<0?(left-p[0])/dx:Infinity,
      dy>0?(bottom-p[1])/dy:dy<0?(top-p[1])/dy:Infinity)
    if(t>=1||t<=0)return false
    const color=colors[type],at=[p[0]+t*dx,p[1]+t*dy]
    path(g,[p,at],color,1.8,[5,4])
    g.save();g.translate(...at);g.rotate(Math.atan2(dy,dx))
    path(g,[[-8,-5],[0,0],[-8,5]],color,2.5)
    g.restore()
    const text=['','独立 ','协同 '][type]+distance.toFixed(2)+' m'
    const width=small?84:92
    const cx=clamp(at[0]+(at[0]>w-100?-1:1)*(width/2+8),left+width/2,right-width/2)
    let cy=at[1]
    if(occupied.some(b=>Math.abs(b.cx-cx)<width&&Math.abs(b.cy-cy)<24))
      cy+=cy>h/2?-26:26
    occupied.push({cx,cy,width})
    panel(g,[cx,cy],width,22,'#081930f7',color+'a6')
    g.font='600 '+(small?11:12)+'px'+font;g.fillStyle=color
    g.fillText(text,cx,cy)
    return true
  }

  // Prefer a fixed screen offset per ID. Keep it between adjacent frames
  // unless a label would cover another body or badge.
  const offsets=new WeakMap()
  const directions=Array.from({length:24},(_,i)=>{
    const a=i*Math.PI/12
    return [Math.sin(a),-Math.cos(a)]
  })
  function labels(g,cam,xy,selected,occupied,d,index){
    const {h,x0,x1,margin,small}=cam
    const width=small?38:50
    const near=small?29:37
    const old=offsets.get(d)
    const saved=old&&Math.abs(index-old.index)<=1?old.dirs:[]
    const hit=[],dirs=[]
    for(const [i,[x,y]] of xy.entries()){
      const active=selected.includes(i)
      const outside=x<x0||x>cam.w||y<margin||y>h-margin
      const baseX=clamp(x,x0+width/2+4,x1-width/2-9)
      const baseY=clamp(y,margin+16,h-margin-13)
      const previous=saved[i]??(i===2?12:0)
      let best
      for(const [id,[dx,dy]] of directions.entries()){
        const cx=clamp(baseX+near*dx*1.36,x0+width/2+4,x1-width/2-9)
        const cy=clamp(baseY+near*dy,margin+16,h-margin-13)
        // Changing the angle slightly costs less than flipping to the other
        // side. No random force, timer or movement when the view is idle.
        const diff=Math.abs(id-previous)
        let cost=Math.min(diff,24-diff)*4
        for(const [px,py] of xy){
          if(Math.abs(py-cy)<(small?22:28)&&Math.abs(px-cx)<width/2+15)cost+=80
        }
        for(const b of occupied){
          if(Math.abs(b.cy-cy)<(b.cost?17:24)&&Math.abs(b.cx-cx)<(width+b.width)/2+3)
            cost+=b.cost?(saved[i]===undefined?60:b.cost):500
        }
        if(!best||cost<best.cost)best={cx,cy,cost,id}
      }
      // At high zoom several offscreen members can share a corner. Stack
      // their labels along the boundary rather than losing a selection target.
      if(best.cost>=500){
        for(const cx of [baseX,x0+width/2+4,x1-width/2-9]){
          for(let cy=margin+16;cy<=h-margin-13;cy+=25){
            const cost=180+Math.hypot(cx-baseX,cy-baseY)
            if(cost>=best.cost||occupied.some(b=>!b.cost&&Math.abs(b.cx-cx)<(width+b.width)/2+3&&Math.abs(b.cy-cy)<24))continue
            best={cx,cy,id:previous,cost}
          }
        }
      }
      const {cx,cy,id}=best
      dirs.push(id)
      occupied.push({cx,cy,width})
      hit.push({x,y,cx,cy})
      const dist=Math.hypot(cx-x,cy-y)||1
      const u=(cx-x)/dist,v=(cy-y)/dist
      if(outside){
        // Keep an identity and a direction to the aircraft when zooming/panning.
        g.save();g.translate(cx,cy);g.rotate(Math.atan2(-v,-u))
        const a=Math.min(width/2/Math.abs(u),11/Math.abs(v))
        path(g,[[a+2,-3],[a+6,0],[a+2,3]],'#d6f2ff',1.8)
        g.restore()
      }else path(g,[[x+u*14,y+v*14],[cx,cy]],'#c3def3ac')
      panel(g,[cx,cy],width,22,active?'#e7f7ff':'#0b1d31f2',active?'#ffffff':'#6689a8')
      g.font='600 12px'+font;g.fillStyle=active?'#09213c':'#e2efff'
      g.fillText((i+1)+' 号'+(small?'':'机'),cx,cy+.5)
    }
    offsets.set(d,{index,dirs})
    return hit
  }

  function map(d,state,selected,fraction,max){
    const {w,h,g}=surface('miluvMap')
    if(w<160||h<130)return []
    const cam=camera(d,state,w,h)
    const {index,trails,layers=[true,true,true]}=state
    const planes=[d.truth,...d.tracks]
    const continuous=d.times[index+1]-d.times[index]<=.101
    const world=planes.map(track=>track[index].map((p,i)=>continuous&&fraction?
      p.map((v,k)=>v+(track[index+1][i][k]-v)*fraction):p))
    const current=world.map(row=>row.map(cam.project))
    const occupied=[]
    g.save()
    stage(g,cam)
    g.save()
    g.beginPath();g.rect(cam.x0,cam.margin-9,w-cam.x0,h-2*cam.margin+18);g.clip()
    groundMarks(g,cam,world[0],selected)
    if(trails)history(g,d,cam,planes,current,index,selected,layers)
    if(selected.length===2){
      for(const [j,xy] of current.entries())if(layers[j]){
        path(g,selected.map(i=>xy[i]),colors[j]+'db',j===0?1.4:2,j===0?[3,4]:[])
      }
    }else{
      path(g,[...current[0],current[0][0]],'#d2e6ff83',1.2,[5,5])
      g.closePath();g.fillStyle='#abdaff09';g.fill()
    }
    for(const [i,p] of current[0].entries()){
      const focus=selected.includes(i)
      aircraft(g,p,focus,cam.k,cam.small)
      for(const j of [1,2]){
        if(!layers[j])continue
        const q=current[j][i]
        const distance=Math.hypot(...world[j][i].map((v,k)=>v-world[0][i][k]))
        if(focus&&offscreen(g,cam,p,q,j,distance,occupied))continue
        occupied.push({cx:q[0],cy:q[1],width:12,cost:focus?16:2})
        path(g,[p,q],colors[j],focus?2.2:1.4)
        if(focus)halo(g,q,20,colors[j]+'70')
        marker(g,q,j,focus?5.6:4.2)
      }
      marker(g,p,0,focus?5.4:4.5)
    }
    g.restore()
    guides(g,cam)
    if(state.detail)inset(g,cam,planes.map(track=>track[index]),selected,max,layers)
    const hit=labels(g,cam,current[0],selected,occupied,d,index)
    if(cam.anchors.length)anchorNames(g,cam,occupied)
    g.restore()
    return hit
  }
  return {map}
})()
