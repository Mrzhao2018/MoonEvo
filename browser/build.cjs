// The default output is portable. Pages also serves on-demand MILUV flights.
const fs = require('node:fs')
const path = require('node:path')
const read = file => fs.readFileSync(file,'utf8')
// Compile the synchronous UI model with the same toolchain as the worker.
// The CommonJS output lives only in the build tree and the standalone page.
function model(){
  require('node:child_process').execFileSync('moon',['build','browser/model','--target','js','--release'],{stdio:'inherit'})
  const source=read('_build/js/release/build/browser/model/model.js')
  if(/<\/script/i.test(source))throw Error('Unsafe inline model')
  return `const studioModel=(()=>{
    const exports={}
    ${source}
    return (op,input)=>{
      const result=JSON.parse(exports.studio(op,JSON.stringify(input)))
      if(result.error)throw Error(result.error)
      return result.value
    }
  })()
  `
}
const shared = read('cmd/view.mbt')
function fragment(name){
  const chunk=shared.split('fn studio_'+name+'()')[1].split('///|')[0]
  const lines=chunk.split(/\r?\n/).filter(l=>l.includes('#|'))
  if(!lines.length)throw Error('Missing '+name)
  return lines.map(l=>l.slice(l.indexOf('#|')+2)).join('\n')
}
const wasm=fs.readFileSync('_build/wasm-gc/release/build/browser/browser.wasm')
const worker=read('browser/engine.js')+'\n'+read('browser/worker.js').replace('__WASM__',wasm.toString('base64'))
const version=read('version.mbt').match(/^pub const VERSION = "([^"]+)"/m)[1]
const miluv=process.argv[3]==='--miluv'
const inputs=!miluv&&process.argv[3]?JSON.parse(read(process.argv[3])):null
const escapeData=value=>JSON.stringify(value).replace(/</g,'\\u003c')
const sample=miluv?escapeData(JSON.parse(read('examples/miluv/sample.json'))):null
const dir='examples/miluv/flights'
const index=miluv?JSON.parse(read(dir+'/index.json')):[]
const dest=process.argv[2]||'out/MoonEvo-Studio.html'
function atlas(){
  const folder=path.join(path.dirname(dest),'miluv')
  fs.mkdirSync(folder,{recursive:true})
  let quick
  for(const item of index){
    const name=item.flight+'.'+item.sha256.slice(0,12)+'.bin'
    if(!/^[a-zA-Z0-9_]+$/.test(item.flight)||item.file!==name)throw Error('Bad MILUV index')
    const bytes=fs.readFileSync(path.join(dir,name))
    if(bytes.length!==item.bytes||require('node:crypto').createHash('sha256').update(bytes).digest('hex')!==item.sha256)
      throw Error('Invalid MILUV data: '+name)
    fs.writeFileSync(path.join(folder,name),bytes)
    if(item.flight==='default_3_random_0'){
      const {rows,anchors}=JSON.parse(require('node:zlib').gunzipSync(bytes))
      quick={anchors,rows:rows.filter(r=>r[0]>=16&&r[0]<44)}
    }
  }
  if(index.length!==15||quick?.rows.length!==840)throw Error('Incomplete flight catalog')
  return escapeData({index,quick})
}
const ui=model()
const presets='const publicTracks='+JSON.stringify(inputs).replace(/</g,'\\u003c')+'\n'
const html=read('browser/index.html').replace('__VERSION__',miluv?'1.2 预览 · 评估引擎 v'+version:version)
  .replace("connect-src 'none'",miluv?"connect-src 'self'":"connect-src 'none'")
  .replace('__MILUV_STYLE__',()=>miluv?read('browser/miluv.css'):'')
  .replace('__MILUV_LAB__',()=>miluv?read('browser/miluv.html').replace('__SAMPLE__',()=>sample).replace('__ATLAS__',atlas):'')
  .replace('__MILUV_SCRIPT__',()=>miluv?['miluv-engine','miluv-plot','miluv-timeline','miluv'].map(name=>read('browser/'+name+'.js')).join('\n'):'')
  .replace('__MILUV_CREDIT__',()=>miluv?read('browser/miluv-credit.html').replace('__MIT__',()=>read('third_party/miluv/LICENSE').replaceAll('&','&amp;').replaceAll('<','&lt;')):'')
  .replace('__LICENSES__',require('./licenses.cjs').markup)
  .replace('__SPAN_COMPARE__',()=>read('browser/compare-segments.html')).replace('__ANNOTATIONS__',()=>read('browser/annotations.html')).replace('__SEGMENT__',()=>read('browser/segment.html')).replace('__QUALITY__',()=>read('browser/quality.html')).replace('__PROJECTS__',()=>read('browser/projects.html')).replace('__START__',()=>read('browser/start.html')).replace('__RACE__',()=>read('browser/race.html'))
  .replace('__THEME__',()=>fragment('theme')+'\n'+read('browser/workspace.css')+'\n'+read('browser/race.css')+'\n'+read('browser/start.css')+'\n'+read('browser/projects.css')+'\n'+read('browser/quality.css')+'\n'+read('browser/offsets.css')+'\n'+read('browser/segment.css')+'\n'+read('browser/annotations.css')+'\n'+read('browser/compare-segments.css')).replace('__BRAND__',()=>fragment('brand'))
  .replace('__WORKER__',()=>worker).replace('__APP__',()=>presets+ui+read('browser/camera.js')+'\n'+read('browser/app.js')+'\n'+read('browser/spatial.js')+'\n'+read('browser/formation.js')+'\n'+read('browser/matrix.js')+'\n'+read('browser/compare.js')+'\n'+read('browser/events.js')+'\n'+read('browser/slam.js')+'\n'+read('browser/guide.js')+'\n'+read('browser/workspace.js')+'\n'+read('browser/race.js')+'\n'+read('browser/distribution.js')+'\n'+read('browser/race-report.js')+'\n'+read('browser/paper.js')+'\n'+read('browser/gallery.js')+'\n'+read('browser/projects.js')+'\n'+read('browser/quality.js')+'\n'+read('browser/offsets.js')+'\n'+read('browser/segment.js')+'\n'+read('browser/annotations.js')+'\n'+read('browser/compare-segments.js')+'\n'+read('browser/start.js'))
fs.mkdirSync(path.dirname(dest),{recursive:true})
fs.writeFileSync(dest,html)
console.log('Built',dest,Buffer.byteLength(html),'bytes')
