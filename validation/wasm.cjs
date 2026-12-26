const assert = require('node:assert/strict')
const fs = require('node:fs')
const evaluate = require('../browser/engine.js')
const wasm = fs.readFileSync('_build/wasm-gc/release/build/browser/browser.wasm')
const out = process.argv[2]
const read = path => fs.readFileSync(path,'utf8')
function compare(a,b,label) {
  if (typeof a === 'number') {
    assert.ok(typeof b === 'number' && Math.abs(a-b) <= 1e-8 * (1+Math.abs(b)), label)
  } else if (a && typeof a === 'object') {
    assert.deepEqual(Object.keys(a).sort(),Object.keys(b).sort(),label)
    for (const k of Object.keys(a)) compare(a[k],b[k],label+'.'+k)
  } else assert.equal(a,b,label)
}
async function checkOffsetScan(){
  const epoch=1700000000000000001n
  const csv=(x,shift=0n)=>'t_ns,robot_id,x,y,z\n'+x.map((v,i)=>
    [epoch+BigInt(i)*10000000n+shift,'A',v,0,0].join(',')).join('\n')
  const input={inspect:'offsets',member:'A',alignment:'none',reference:csv([10,0,1]),
    estimate:csv([1,0,1]),offsets_ns:['0','10000000']}
  async function scan(options={}){
    const result=await evaluate(wasm,{...input,...options})
    assert.equal(result.error,undefined)
    return result.scan
  }
  // +10 ms drops the difficult first point. On equal support, zero wins.
  const base=await scan()
  assert.deepEqual([base.total,base.common],[3,2])
  assert.deepEqual(base.common_times_ns,['1700000000010000001','1700000000020000001'])
  compare(base.rows,[
    {offset_ns:'0',valid:3,coverage:1,rmse_m:Math.sqrt(27),common_rmse_m:0},
    {offset_ns:'10000000',valid:2,coverage:2/3,rmse_m:1,common_rmse_m:1}
  ],'scan support')
  const config=JSON.parse(read('examples/pair.json'))
  config.estimate[0].offset_ns='1'
  const shifted=await scan({config:JSON.stringify(config),estimate:csv([1,0,1],-1n)})
  assert.deepEqual(shifted,base,'candidate offsets add to the configured nanosecond shift')

  const interp=await scan({offsets_ns:['0','5000000'],interpolate_ns:'10000000'})
  assert.equal(interp.interpolate_ns,'10000000')
  assert.deepEqual(interp.common_times_ns,base.common_times_ns)
  compare(interp.rows[1].common_rmse_m,.5,'interpolated midpoint')
  const disjoint=await scan({offsets_ns:['-20000000','0','20000000']})
  assert.deepEqual(disjoint.rows.map(r=>r.valid),[1,3,1])
  assert.deepEqual(disjoint.common_times_ns,[])
  assert.ok(disjoint.rows.every(r=>r.common_rmse_m===null))

  const kitti=[0,1,2].map(x=>[1,0,0,x,0,1,0,0,0,0,1,0].join(' ')).join('\n')
  const mixed={...input,inspect:'quality',estimate_format:'kitti',estimate:kitti}
  assert.match((await evaluate(wasm,mixed)).error,/KITTI/)
  for(const opts of [{format:'kitti',reference:kitti,estimate:kitti},{sync_mode:'evo'},{member:'B'},
    {offsets_ns:['0']},{offsets_ns:['1','2']},{offsets_ns:['0','0']},{offsets_ns:['1','0']},
    {offsets_ns:Array.from({length:102},(_,i)=>String(i))}]){
    assert.ok((await evaluate(wasm,{...input,...opts})).error,JSON.stringify(opts))
  }
}
async function checkSegment(){
  async function segment(request,first_ns,last_ns){
    const result=await evaluate(wasm,{...request,inspect:'segment',first_ns,last_ns})
    assert.equal(result.error,undefined)
    const s=result.segment
    assert.deepEqual(s.segment_ns,[first_ns,last_ns])
    assert.deepEqual([s.evaluation_start_ns,s.evaluation_last_ns],s.segment_ns)
    return s
  }
  async function compareSegments(request,segments_ns){
    const result=await evaluate(wasm,{...request,inspect:'segments',segments_ns})
    assert.equal(result.error,undefined)
    const expected=[]
    for(const bounds of segments_ns){
      const {segment_ns,frames,complete,metrics,peaks,stability,events,shapes}=await segment(request,...bounds)
      expected.push({segment_ns,frames,complete,metrics,peaks,stability,
        tracking:events.filter(e=>e.kind==='tracking').length,
        missing:events.filter(e=>e.kind==='missing').length,
        rank_loss:shapes.length?shapes.filter(s=>s.actual?.rank<3).length:null,
        rank_unknown:shapes.length?shapes.filter(s=>!s.actual).length:null})
    }
    assert.deepEqual(result,{segments:expected},'compact rows match single segments in request order')
  }
  // Two nanoseconds apart, with the last frame at Int64.MAX_VALUE.
  const t=i=>String(9223372036854775807n-2n*BigInt(8-i))
  const errors=[1,1,1,8,2,3,4,0,0]
  const csv=estimate=>'t_ns,robot_id,x,y,z,qx,qy,qz,qw\n'+errors.map((dx,i)=>
    [t(i),'A',i+(estimate?dx:0),i%2,0,0,0,0,1].join(',')).join('\n')
  const config=JSON.parse(read('examples/pair.json'))
  config.fit_ns=[t(0),t(3)]
  config.eval_ns=[t(3),t(8)]
  const files={reference:csv(false),estimate:csv(true)}
  const request={...files,config:JSON.stringify(config)}
  const full=await evaluate(wasm,request)
  assert.equal(full.error,undefined)
  const s=await segment(request,t(4),t(5))
  assert.equal(s.frames,2)
  assert.deepEqual(s.config.eval_ns,config.eval_ns)
  assert.deepEqual(s.alignment,full.summary.alignment)
  compare(s.metrics['individual:A'].rmse,Math.sqrt(2.5),'fit retained outside segment')
  const rpe=s.metrics['rpe:A']
  assert.deepEqual([rpe.total,rpe.valid,rpe.rmse],[1,1,1],'exclude the incoming step')
  const [e]=s.events
  assert.deepEqual([e.first,e.peak,e.last,e.peak_ns,e.peak_m,e.end,e.return_ns],
    [0,1,1,t(5),3,'open',null],'clip the peak and recovery to the segment')
  for(const [first_ns,last_ns] of [[t(2),t(4)],[t(4),t(8)],[t(5),t(4)],
    [String(BigInt(t(4))+1n),t(6)],[t(4),String(BigInt(t(6))-1n)]]){
    assert.ok((await evaluate(wasm,{...request,inspect:'segment',first_ns,last_ns})).error,
      'invalid or invisible endpoints '+first_ns+'…'+last_ns)
  }
  const one=await segment(files,t(8),t(8))
  assert.equal(one.frames,1)
  assert.equal(one.metrics['rpe:A'].reason,'insufficient_frames')
  const gap=await segment({demo:'timing'},'9000000000','9450000000')
  assert.deepEqual([gap.frames,gap.metrics['raw:A'].valid,gap.metrics['raw:A'].rmse],[10,0,null])
  assert.deepEqual(gap.events.map(e=>[e.kind,e.first,e.last,e.end]),[['missing',0,9,'open']])
  const team=await segment({demo:'tetra'},'15950000000','17100000000')
  assert.ok(team.events.some(e=>e.first===0&&e.evidence.pattern==='rank_loss'))
  assert.ok(team.events.some(e=>e.first===21&&e.last===23&&e.evidence.pattern==='leader_missing'))
  // Out of order, overlapping and single-frame intervals all keep the original fit.
  const windows=[[6,7],[3,7],[4,5],[5,5],[4,7],[3,5]].map(pair=>pair.map(t))
  await compareSegments({...request,rotation:'yes',threshold_m:'2.5'},windows)
  await compareSegments({demo:'tetra'},[team.segment_ns,['17000000000','17100000000']])
  const tum={format:'tum',alignment:'none',reference:read('examples/tracks/truth.tum'),
    estimate:read('examples/tracks/partial.tum')}
  const spans=[['2000000000','4000000000'],['1000000000','2000000000']]
  await compareSegments({...tum,sync_mode:'evo'},spans)
  await compareSegments({...tum,interpolate_ns:'2000000000'},spans)
  const a=windows[0]
  for(const segments_ns of [undefined,[],[a],[...windows,[t(3),t(4)]],[a,a],[a,['0'+a[0],a[1]]],
    [a,[t(2),t(4)]],[a,[t(4),t(8)]],[a,[t(5),t(4)]],[a,[t(3)]],[a,[...a,t(7)]],
    [a,[0,t(4)]],[a,[t(3),'bad']],[a,[t(4),String(BigInt(t(5))-1n)]]]){
    const invalid=await evaluate(wasm,{...request,inspect:'segments',segments_ns})
    assert.ok(invalid.error,'invalid segment list '+JSON.stringify(segments_ns))
    assert.equal(invalid.segments,undefined,'no partial comparison on failure')
  }
}
async function main(){
  await checkOffsetScan()
  await checkSegment()
  {
  const tum=name=>read('examples/tracks/'+name+'.tum')
  const pose=await evaluate(wasm,{format:'tum',reference:tum('truth'),estimate:tum('partial'),alignment:'none'})
  assert.equal(pose.error,undefined)
  const axes=pose.orientations[pose.ids[0]]
  assert.equal(axes.length,pose.time.length)
  assert.deepEqual(axes[0],[[1,0,0],[0,1,0],[0,0,1]])
  assert.equal(axes[3],null)
  const request={format:'tum',estimate_format:'tum',reference:tum('truth'),alignment:'sim3',
    algorithms:['full','partial'].map(label=>({label,text:tum(label)}))}
  const tracks=await evaluate(wasm,request)
  assert.equal(tracks.error,undefined)
  const slice=await evaluate(wasm,{...request,eval_ns:['2000000000','5000000000']})
  assert.deepEqual(slice.truth,tracks.truth.slice(2,5))
  assert.deepEqual(slice.race.transforms,tracks.race.transforms)
  assert.deepEqual(slice.positions,tracks.positions.map(t=>t.slice(2,5)))
  assert.deepEqual(slice.race.metrics.rpe_m.common_indices,[])
  assert.equal(tracks.positions[1][3],null)
  assert.equal(tracks.race.fit_times_ns.length,6)
  assert.deepEqual(tracks.race.metrics.rpe_m.common_indices,[1,2,5,6])
  for(const [j,points] of tracks.positions.entries())for(const [i,p] of points.entries()){
    if(p)compare(Math.hypot(...p.map((v,k)=>v-tracks.truth[i][k])),tracks.race.metrics.ape_m.runs[j].values[i],'aligned geometry')
  }
  assert.match((await evaluate(wasm,{...request,algorithms:request.algorithms.slice(1)})).error,/estimates/)
  }
  // Check point geometry on the complete synthetic pass, not just the bookmarks.
  const pass=await evaluate(wasm,{demo:'corridor'})
  const nominal=await evaluate(wasm,{demo:'nominal'})
  assert.equal(pass.error,undefined)
  assert.match(pass.documents['events.csv'],/9,tracking,2950000000,6250000000,4600000000,/)
  assert.match(pass.documents['report.md'],/9 \/ y 运动时移 1\.2 s/)
  assert.ok(pass.documents['metrics.tex'].includes('\\end{tabular}'))
  assert.ok(pass.overview.startsWith('<svg'))
  assert.equal(pass.time.length,400)
  let minPair=Infinity,minWall=Infinity,maxError=0,peak=-1
  for(let i=0;i<400;i++){
    const points=[]
    for(const id of pass.ids){
      const [ref,p]=pass.tracks[id][i]
      assert.deepEqual(nominal.tracks[id][i],[ref,ref])
      if(id!=='9'||i<=40||i>=144)assert.deepEqual(p,ref)
      const err=Math.abs(p[1]-ref[1])
      if(err>maxError){maxError=err;peak=i}
      for(const q of points)minPair=Math.min(minPair,Math.hypot(...p.map((x,k)=>x-q[k])))
      points.push(p)
      minWall=Math.min(minWall,Math.hypot(Math.max(0,Math.abs(p[0])-1.5),Math.max(0,1.2-Math.abs(p[1]))))
    }
  }
  const control=pass.summary.control['9']
  compare(control.axes.y.lag.seconds,1.2,'estimated lateral lag')
  assert.equal(control.axes.x.lag,null)
  assert.equal(control.axes.y.step,null)
  const dy=pass.tracks['9'].map(([r,m])=>m[1]-r[1])
  const diff=v=>v.slice(1).map((a,i)=>(a-v[i])*20)
  const rms=v=>Math.sqrt(v.reduce((s,x)=>s+x*x,0)/v.length)
  compare(control.velocity_rmse_m_s,rms(diff(dy)),'velocity derivative')
  compare(control.acceleration_rmse_m_s2,rms(diff(diff(dy))),'acceleration derivative')
  assert.equal(peak,92)
  assert.equal(pass.summary.events.length,1)
  const event=pass.summary.events[0]
  assert.deepEqual([event.first,event.peak,event.return_ns,event.end],[59,92,'6300000000','recovered'])
  assert.equal(event.evidence.pattern,'isolated')
  compare(event.timing_hint_s.y,1.2,'lag clue')
  assert.equal(pass.summary.stability.valid,18000)
  compare(event.peak_m,maxError,'event peak')
  assert.ok((await evaluate(wasm,{demo:'pair',threshold_m:'-1'})).error)
  assert.ok(minWall>=.39999&&minPair>=.74999)
  compare(maxError,.6355935,'delayed contraction')
  compare(pass.summary.metrics['holdout:9'].maximum,maxError,'holdout isolates lag')
  assert.ok(pass.summary.metrics['holdout:2'].maximum<1e-9)
  console.log('corridor min pair, wall, peak (m)',minPair,minWall,maxError)
  // The Studio flight eases into the same five checkpoints as the step fixture.
  const flight=await evaluate(wasm,{demo:'flight'})
  assert.equal(flight.error,undefined)
  assert.equal(flight.summary.control['4'].velocity_samples,378)
  assert.equal(flight.summary.control['4'].acceleration_samples,376)
  const altitude=(id,i)=>flight.tracks[id][i][1]?.[2]
  assert.equal(altitude('9',100),.92)
  assert.equal(altitude('8',240),.3)
  assert.equal(altitude('4',340),undefined)
  assert.ok(Math.abs(altitude('8',230)-.86)<1e-10)
  for(const id of flight.ids){
    for(let i=1;i<flight.time.length;i++){
      const a=altitude(id,i-1),b=altitude(id,i)
      if(a!=null&&b!=null)assert.ok(Math.abs(a-b)<.105,'unexpected jump at '+id+' '+i)
    }
  }
  for (const demo of ['pair','direction','tetra','timing','custom']) {
    const request = demo === 'custom' ? {
      config:read('examples/pair.json'),reference:read('examples/reference.csv'),
      estimate:read('examples/estimate.csv')
    } : {demo}
    const result = await evaluate(wasm,request)
    assert.equal(result.error,undefined)
    if(demo==='timing'){
      const {sampling,axes}=result.summary.control.A
      assert.match(result.documents['report.md'],/resampled\|230\/240\|2\|0–179/)
      assert.equal(sampling.paired,230)
      assert.equal(sampling.last,179)
      assert.equal(sampling.grid_count,179)
      assert.equal(axes.x.lag,null)
      assert.equal(axes.y.lag.long_shift,false)
      assert.equal(axes.y.lag.support,57)
      compare(axes.y.lag.seconds,.4,'lane change')
    }
    if(demo==='direction'){
      const gap=key=>{const [p,q]=result.vectors[key][120];return Math.hypot(...p.map((v,j)=>v-q[j]))}
      assert.ok(Math.abs(gap('A|B')-Math.SQRT2)<1e-9 && gap('B|A')<1e-9)
    }
    if(demo==='tetra'){
      assert.deepEqual([...new Set(result.summary.events.map(e=>e.evidence.pattern))].sort(),
        ['common_shift','isolated','leader_missing','rank_loss'])
      assert.equal(result.summary.stability.valid,17820)
      const ideal=await evaluate(wasm,{demo:'ideal'})
      const item=(label,r)=>({label,summary:r.summary,csv:r.csv})
      const reports=[item('tetra',result),item('ideal',ideal)]
      const {comparison:c,error,table}=await evaluate(wasm,{compare:reports})
      assert.equal(error,undefined)
      assert.match(table,/tetra\|raw\|10\|3980/)
      assert.equal(c.rows.find(x=>x.metric==='raw:4').common,380)
      assert.equal(c.aggregates.raw[0].samples,3980)
      assert.equal(c.aggregates.raw[1].equal_series,0)
      assert.ok(Math.abs(c.aggregates.raw[0].equal_series-.19503629891570656)<1e-9)
      const pair=await evaluate(wasm,{demo:'pair'})
      assert.match((await evaluate(wasm,{compare:[reports[0],item('pair',pair)]})).error,/incompatible/)
    }
    if(demo==='tetra')assert.equal(result.vectors['1|4'][0],null)
    const base = out+'/'+demo+'/'
    assert.equal(result.time.length,result.summary.frames)
    for(const id of result.ids)assert.equal(result.tracks[id].length,result.time.length)
    if(demo==='tetra')assert.equal(result.tracks['4'][345][1],null)
    const rows = read(base+'samples.csv').trimEnd().split(/\r?\n/)
    const actual = result.csv.trimEnd().split('\n')
    assert.equal(actual.length,rows.length)
    for(let i=0;i<rows.length;i++){
      const a=actual[i].split(','), b=rows[i].split(',')
      if(i && a[4]==='1'){
        compare(Number(a[3]),Number(b[3]),demo+' line '+i)
        a[3]=b[3]
      }
      assert.equal(a.join(','),rows[i])
    }
    compare(result.summary,JSON.parse(read(base+'summary.json')),demo)
    console.log(demo,rows.length-1,'rows verified')
  }
  // Two asynchronous clocks with jitter, a delayed pulse and a dropped block.
  function pulse(skew, delay, dropped) {
    const lines=['t_ns,robot_id,x,y,z']
    for(let i=0;i<240;i++){
      if(dropped && i>=180 && i<190)continue
      const ms=i*50+[0,2,2,0,0][i%5]+skew
      const u=Math.max(0,Math.min(1,(ms-delay-3000)/3000))
      lines.push((1700000000000000000n+BigInt(ms)*1000000n)+',A,'+(u*u*(3-2*u))+',0,0')
    }
    return lines.join('\n')
  }
  for(const delay of [-300,0,400]){
    const result=await evaluate(wasm,{reference:pulse(0,0,false),estimate:pulse(9,delay,true),tolerance_ns:'10000000'})
    const c=result.summary.control.A
    assert.equal(c.sampling.method,'resampled')
    assert.equal(c.sampling.max_skew_ns,'9000000')
    assert.equal(c.sampling.segments,2)
    assert.equal(c.sampling.last,179)
    assert.equal(c.axes.x.step,null)
    compare(c.axes.x.lag.seconds,delay/1000,'asynchronous pulse lag')
    assert.ok(result.summary.events.some(e=>e.kind==='missing' && e.first===180 && e.last===189))
  }
  const reference='t_ns,robot_id,x,y,z\n1700000000000000001,机🚁,0,0,0\n1700000000000000002,机🚁,1,0,0'
  const estimate=reference.replace('000000002,','000000003,').replace(',1,0,0',',2,0,0')
  const r=await evaluate(wasm,{reference,estimate,interpolate_ns:'2'})
  assert.deepEqual(r.tracks['机🚁'][1],[[1,0,0],[1,0,0]])
  assert.equal(r.summary.metrics['raw:机🚁'].rmse,0)
  assert.equal(r.summary.evaluation_last_ns,'1700000000000000002')
  const odd=reference.replaceAll('机🚁','=a_1&<b>')
  const special=await evaluate(wasm,{reference:odd,estimate:odd.replaceAll(',0,0,0',',2,0,0')})
  assert.match(special.documents['events.csv'],/\n'=a_1/)
  assert.ok(special.documents['metrics.tex'].includes('a\\_1\\&'))
  assert.ok(!special.documents['report.md'].includes('<b>'))
  const tum='0.000000001 1 2 3 0 0 0 1\n0.000000002 2 3 4 0 0 0 1'
  assert.equal((await evaluate(wasm,{reference:tum,estimate:tum,format:'tum'})).summary.metrics['raw:A'].valid,2)
  assert.ok((await evaluate(wasm,{reference,estimate:'bad'})).error)
}
main().catch(err=>{console.error(err);process.exitCode=1})
