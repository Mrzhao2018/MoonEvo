// Build a portable HTML file with no network or runtime dependencies.
const fs = require('node:fs')
const path = require('node:path')
const read = file => fs.readFileSync(file,'utf8')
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
const inputs=process.argv[3]?JSON.parse(read(process.argv[3])):null
const presets='const publicTracks='+JSON.stringify(inputs).replace(/</g,'\\u003c')+'\n'
const html=read('browser/index.html').replace('__VERSION__',version)
  .replace('__LICENSES__',require('./licenses.cjs').markup)
   .replace('__SPAN_COMPARE__',()=>read('browser/compare-segments.html')).replace('__ANNOTATIONS__',()=>read('browser/annotations.html')).replace('__SEGMENT__',()=>read('browser/segment.html')).replace('__QUALITY__',()=>read('browser/quality.html')).replace('__PROJECTS__',()=>read('browser/projects.html')).replace('__START__',()=>read('browser/start.html')).replace('__RACE__',()=>read('browser/race.html'))
  .replace('__THEME__',()=>fragment('theme')+'\n'+read('browser/workspace.css')+'\n'+read('browser/race.css')+'\n'+read('browser/start.css')+'\n'+read('browser/projects.css')+'\n'+read('browser/quality.css')+'\n'+read('browser/offsets.css')+'\n'+read('browser/segment.css')+'\n'+read('browser/annotations.css')+'\n'+read('browser/compare-segments.css')).replace('__BRAND__',()=>fragment('brand'))
  .replace('__WORKER__',()=>worker).replace('__APP__',()=>presets+read('browser/camera.js')+'\n'+read('browser/app.js')+'\n'+read('browser/spatial.js')+'\n'+read('browser/formation.js')+'\n'+read('browser/matrix.js')+'\n'+read('browser/compare.js')+'\n'+read('browser/events.js')+'\n'+read('browser/slam.js')+'\n'+read('browser/guide.js')+'\n'+read('browser/workspace.js')+'\n'+read('browser/race.js')+'\n'+read('browser/distribution.js')+'\n'+read('browser/race-report.js')+'\n'+read('browser/paper.js')+'\n'+read('browser/gallery.js')+'\n'+read('browser/projects.js')+'\n'+read('browser/quality.js')+'\n'+read('browser/offsets.js')+'\n'+read('browser/segment.js')+'\n'+read('browser/annotations.js')+'\n'+read('browser/compare-segments.js')+'\n'+read('browser/start.js'))
const dest=process.argv[2]||'out/MoonEvo-Studio.html'
fs.mkdirSync(path.dirname(dest),{recursive:true})
fs.writeFileSync(dest,html)
console.log('Built',dest,Buffer.byteLength(html),'bytes')
