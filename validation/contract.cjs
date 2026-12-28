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
console.log('Schema 1 and example configuration verified for',version)
