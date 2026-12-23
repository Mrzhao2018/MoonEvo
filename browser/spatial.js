// Camera-space depth is positive away from the viewer. The focal distance
// covers the entire track, independent of the playhead and wheel zoom.
let perspective=false,following=false,followTrack=null
function projection(origin,x0,y0,scale,distance,mid=0){
  const ca=Math.cos(yaw),sa=Math.sin(yaw),cb=Math.cos(pitch),sb=Math.sin(pitch)
  const depth=([a,b,c])=>((a-origin[0])*sa+(b-origin[1])*ca)*cb-(c-origin[2])*sb
  function project(p){
    const x=p[0]-origin[0],y=p[1]-origin[1],z=p[2]-origin[2]
    const k=perspective?distance/Math.max(.2*distance,distance+depth(p)):1
    return [x0+scale*k*(ca*x-sa*y),y0-scale*k*((sa*x+ca*y)*sb+cb*z+mid)]
  }
  // Grid endpoints can be behind the camera even when every pose is visible.
  project.segment=([a,b])=>{
    if(!perspective)return [project(a),project(b)]
    const da=depth(a)+.8*distance,db=depth(b)+.8*distance
    if(da<0&&db<0)return []
    if(da>=0&&db>=0)return [project(a),project(b)]
    const cross=a.map((v,j)=>v+(b[j]-v)*da/(da-db))
    return [project(da<0?cross:a),project(db<0?cross:b)]
  }
  project.depth=depth
  return project
}
function cameraControls(){
  const forming=panel==='formation'
  el('follow').hidden=forming
  el('follow').setAttribute('aria-pressed',following)
  el('orbit').setAttribute('aria-pressed',perspective)
  el('flat').setAttribute('aria-pressed',!perspective&&pitch===Math.PI/2&&yaw===0)
}
function singleScene(){
  if(panel==='path'&&slamView?.split){slamView.split=false;resetView()}
}
el('follow').onclick=()=>{
  singleScene()
  following=!following
  zoom=following?2.2:1
  scene()
}
function followReference(){
  const id=robot.value||selected
  if(followTrack?.id===id)return displayPoint(followTrack.frames)
  const points=paths.find(t=>!t.side&&t.id===id)?.points
  if(!points)return null
  // Hold the camera across missing samples. Never fill the plotted track.
  let last=points.find(Boolean)||pathFit.origin
  followTrack={id,frames:points.map(p=>last=p||last)}
  return displayPoint(followTrack.frames)
}
function displayPoint(points){
  const p=points[frame],q=points[frame+1]
  return !blend||!p||!q?p:p.map((v,j)=>v+(q[j]-v)*blend)
}
function trailLight(g,points,color,width){
  g.save();g.lineCap='round';g.shadowColor=color;g.shadowBlur=9
  for(let i=1;i<points.length;i++){
    if(!points[i-1]||!points[i])continue
    const t=i/(points.length-1)
    g.globalAlpha=t*.86
    line(g,[points[i-1],points[i]],color,width*(.4+.6*t))
  }
  g.restore()
}
function axes3D(g,x,y,length,rotation,tf,caption){
  const ca=Math.cos(yaw),sa=Math.sin(yaw),cb=Math.cos(pitch),sb=Math.sin(pitch)
  const axes=['X','Y','Z'].map((label,i)=>{
    const a=rotation?rotation.map(row=>row[i]):[0,1,2].map(j=>Number(i===j))
    const [u,v,w]=tf?tf.r.map(r=>r.x*a[0]+r.y*a[1]+r.z*a[2]):a
    const b=u*sa+v*ca
    return {label,color:['#ff8794','#50eed2','#7ab6ff'][i],dx:length*(u*ca-v*sa),dy:-length*(b*sb+w*cb),z:b*cb-w*sb}
  })
  g.save();g.lineCap='round';g.textAlign='center';g.textBaseline='middle';g.font='bold 11px Consolas'
  if(caption){
    dot(g,x,y,36,'#061325bb')
    g.fillStyle='#a9bfd5';g.fillText(caption,x,y+44)
  }
  for(const {label,color,dx,dy} of axes.sort((a,b)=>b.z-a.z)){
    line(g,[[x,y],[x+dx,y+dy]],'#081626',5)
    line(g,[[x,y],[x+dx,y+dy]],color,2.4)
    dot(g,x+dx,y+dy,2.7,color)
    if(caption&&Math.hypot(dx,dy)>6){g.fillStyle=color;g.fillText(label,x+dx*1.45,y+dy*1.45)}
  }
  dot(g,x,y,2.5,'white');g.restore()
}
function groundShadow(g,foot,point,color){
  if(Math.hypot(foot[0]-point[0],foot[1]-point[1])<9)return
  g.save();g.translate(...foot);g.scale(1,Math.max(.18,Math.abs(Math.sin(pitch))))
  dot(g,0,0,12,'#03091366');dot(g,0,0,6,'#03091388');dot(g,0,0,2,color)
  g.restore();line(g,[foot,point],color,1,[3,4])
}
function spatialKey(g,width,height,rotation){
  if(width>400&&height>190)axes3D(g,46,height-58,20,null,null,'WORLD')
  el('bodyAxes').hidden=!rotation
}
