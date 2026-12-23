// Fit the full history once per camera preset, never to a moving frame.
function frameTracks(tracks,mid,a,b){
  let x0=Infinity,x1=-Infinity,y0=Infinity,y1=-Infinity,floor=Infinity
  const ca=Math.cos(a),sa=Math.sin(a),sb=Math.sin(b),cb=Math.cos(b)
  for(const track of tracks)for(const p of track){
    if(!p)continue
    const x=p[0]-mid[0],y=p[1]-mid[1],z=p[2]-mid[2]
    const u=ca*x-sa*y,v=(sa*x+ca*y)*sb+z*cb
    x0=Math.min(x0,u);x1=Math.max(x1,u);y0=Math.min(y0,v);y1=Math.max(y1,v)
    floor=Math.min(floor,p[2])
  }
  if(x0===Infinity)return {origin:[0,0,0],floor:0,scale:()=>1}
  const u=(x0+x1)/2,v=(y0+y1)/2
  const origin=[mid[0]+ca*u+sa*sb*v,mid[1]-sa*u+ca*sb*v,mid[2]+cb*v]
  const spanX=Math.max(.01,x1-x0),spanY=Math.max(.01,y1-y0)
  return {origin,floor,scale:(w,h)=>Math.min(Math.max(1,w)/spanX,Math.max(1,h)/spanY)}
}
function sceneGrid(g,project,origin,floor,scale,angle){
  const step=10**Math.floor(Math.log10(90/scale))
  // Avoid edge-on stripes for XZ camera views.
  if(Math.abs(Math.sin(angle))<.1)return step
  const width=g.canvas.clientWidth,height=g.canvas.clientHeight
  const count=Math.min(55,Math.ceil(Math.max(width,height)/(step*scale)))
  const base=origin.map(v=>Math.round(v/step)*step)
  for(let k=-count;k<=count;k++)for(const swap of [false,true]){
    const pair=[-count,count].map(n=>[base[0]+step*(swap?n:k),base[1]+step*(swap?k:n),floor])
    const ends=project.segment?project.segment(pair):pair.map(p=>project(p))
    line(g,ends,(Math.round(base[swap?1:0]/step)+k)%5?'#40648736':'#50789855',1)
  }
  return step
}
