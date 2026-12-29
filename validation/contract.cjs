// Public output contract. Keep these expectations independent of the serializer.
const assert = require('node:assert/strict')
const fs = require('node:fs')
const root = process.argv[2]
const read = file=>fs.readFileSync(file,'utf8')
const version = read('version.mbt').match(/^pub const VERSION = "([^"]+)"/m)[1]
const headers = {
  'samples.csv':'t_ns,id,metric,value,valid,reason,source_lines,jsonl_line,fallback_id',
  'events.csv':'id,kind,first_ns,last_ns,peak_ns,peak_m,return_ns,end,duration_s,pattern,affected,mean_offset_m,centered_rmse_m,lag_x_s,lag_y_s,lag_z_s'
}
for(const name of ['pair','custom','compact','timing','direction','tetra']){
  const dir = root+'/'+name+'/'
  const s = JSON.parse(read(dir+'summary.json'))
  assert.equal(s.version,version)
  assert.equal(s.schema_version,1)
  assert.equal(s.units,'m, ns, deg; shape diagnostics dimensionless')
  assert.ok(Number.isSafeInteger(s.frames) && s.frames>0)
  for(const t of [s.evaluation_start_ns,s.evaluation_last_ns,...s.alignment.fit_times_ns]){
    assert.equal(typeof t,'string')
    assert.match(t,/^-?\d+$/)
  }
  assert.equal(s.alignment.direction,'estimate_to_reference')
  assert.deepEqual(JSON.parse(read(dir+'alignment.json')),s.alignment)
  for(const [key,m] of Object.entries(s.metrics)){
    assert.ok(Number.isSafeInteger(m.valid) && Number.isSafeInteger(m.total))
    assert.ok(m.valid>=0 && m.valid<=m.total,key)
    for(const field of ['mean','rmse','median','p95','maximum']){
      if(m.valid)assert.ok(Number.isFinite(m[field]),key+'.'+field)
      else assert.equal(m[field],null,key+'.'+field)
    }
  }
  for(const [file,header] of Object.entries(headers)){
    if(name==='compact'&&file==='samples.csv')assert.ok(!fs.existsSync(dir+file))
    else assert.equal(read(dir+file).split(/\r?\n/,1)[0],header)
  }
  for(const [id,{advice}] of Object.entries(s.quality.robots)){
    assert.ok(Array.isArray(advice),id)
    for(const {code,level,scope,evidence,suggestion} of advice){
      assert.match(code,/^[a-z_]+$/)
      assert.ok(['warning','info'].includes(level))
      assert.ok(['input','sync','evaluation'].includes(scope))
      assert.ok(evidence.trim()&&suggestion.trim(),code)
    }
  }
  if(name==='timing'){
    const notes=s.quality.robots.A.advice
    const md=read(dir+'report.md')
    assert.match(notes.find(n=>n.code==='long_gaps').evidence,/548 ms/)
    assert.match(notes.find(n=>n.code==='missing_observations').evidence,/10 个时刻未配到估计样本/)
    for(const code of ['long_gaps','unmatched_axis','missing_observations']){
      const note=notes.find(n=>n.code===code)
      assert.ok(note&&md.includes(note.evidence)&&md.includes(note.suggestion),code)
    }
  }
  if(name==='custom'){
    assert.deepEqual(s.config,JSON.parse(read('examples/pair.json')))
    assert.ok(Math.abs(s.metrics['distance_abs:A|B'].rmse-.2)<1e-12)
  }
}
// Partial misses the only metre of error in Full. Fit both tracks on the
// intersection, but keep the missing frame in each run's coverage denominator.
const tracks = JSON.parse(read(root+'/tracks/tracks.json'))
assert.equal(tracks.version,version)
assert.equal(tracks.schema_version,1)
assert.deepEqual(tracks.config,JSON.parse(read('examples/tracks/job.json')))
assert.deepEqual(tracks.labels,['Full','Partial'])
const times = [0,1,2,3,4,5,6].map(s=>String(s*1e9))
const common = [0,1,2,4,5,6]
assert.deepEqual(tracks.times_ns,times)
assert.deepEqual(tracks.fit_times_ns,common.map(i=>times[i]))
const {ape_m:ape,rpe_m:rpe} = tracks.metrics
assert.deepEqual(ape.common_indices,common)
const [full,partial] = ape.runs
assert.deepEqual([full.available.valid,full.available.total,full.coverage],[7,7,1])
assert.deepEqual([partial.available.valid,partial.available.total,partial.coverage],[6,7,6/7])
assert.equal(partial.values[3],null)
assert.ok(Math.abs(full.available.rmse - Math.sqrt(1/7)) < 1e-12)
assert.equal(full.common.valid,6)
assert.ok(Number.isFinite(full.common.rmse) && Math.abs(full.common.rmse) < 1e-12)
// Losing frame 3 also invalidates both adjoining one-step displacements.
assert.deepEqual(rpe.common_indices,[1,2,5,6])
assert.deepEqual(rpe.runs[1].values.slice(3,5),[null,null])
assert.deepEqual([rpe.runs[1].available.valid,rpe.runs[1].available.total],[4,6])
console.log('Schema 1, example configuration and missing-frame comparison verified for',version)
