// Run on the extracted ZIP before any example commands write results into it.
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const evaluate = require('../browser/engine.js')

async function check(dir,version){
  const expected=[
    'moonevo.exe','MoonEvo-Studio.html','portable.md','LICENSE','NOTICE',
    'examples/pair.json','examples/reference.csv','examples/estimate.csv',
    ...['truth.tum','full.tum','partial.tum','job.json'].map(f=>'examples/tracks/'+f),
    ...['LICENSE','NOTICE','VERSION'].map(f=>'third_party/moonbitlang-core/'+f)
  ]
  const files=fs.readdirSync(dir,{recursive:true})
    .filter(f=>fs.statSync(path.join(dir,f)).isFile()).map(f=>f.split(path.sep).join('/'))
  assert.deepEqual(files.sort(),expected.sort(),'Unexpected portable archive contents')

  const html=fs.readFileSync(path.join(dir,'MoonEvo-Studio.html'),'utf8')
  assert.ok(html.includes('<script>const publicTracks=null\n'),'Studio must not include a dataset')
  const model=fs.readFileSync('_build/js/release/build/browser/model/model.js','utf8')
  assert.ok(model.length&&html.includes(model),'Rebuild Studio with the current MoonBit UI model')
  assert.ok(html.includes('MoonEvo Studio · v'+version+'</span>'),'Studio footer version mismatch')
  // The footer comes from version.mbt, even if a previous Wasm build was bundled.
  const encoded=html.match(/Uint8Array\.from\(atob\('([A-Za-z0-9+/=]+)'\)/)
  assert.ok(encoded,'Missing Studio worker')
  const bytes=Buffer.from(encoded[1],'base64')
  assert.ok(bytes.equals(fs.readFileSync('_build/wasm-gc/release/build/browser/browser.wasm')),
    'Rebuild Studio with the current Wasm module')
  const result=await evaluate(bytes,{demo:'timing'})
  assert.equal(result.error,undefined)
  assert.equal(result.summary.version,version,'Embedded engine version mismatch')
  assert.equal(result.summary.schema_version,1)
  assert.ok(result.summary.quality.robots.A.advice.some(n=>n.code==='missing_observations'))
  console.log('Verified portable contents and embedded Studio engine',version)
}

check(process.argv[2],process.argv[3]).catch(e=>{console.error(e);process.exitCode=1})
