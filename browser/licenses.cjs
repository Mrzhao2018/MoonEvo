const fs=require('node:fs')
const path=require('node:path')
const assert=require('node:assert/strict')
const read=file=>fs.readFileSync(file,'utf8')

// Resolve the toolchain recorded by moon build, even with a custom MOON_HOME.
function core(target){
  const manifest=JSON.parse(read('_build/'+target+'/release/build/all_pkgs.json'))
  const pkg=manifest.packages.find(p=>p.root==='moonbitlang/core')
  assert(pkg?.artifact,'Cannot identify moonbitlang/core in '+target+' build')
  let dir=path.dirname(path.resolve(pkg.artifact))
  while(!fs.existsSync(path.join(dir,'moon.mod'))){
    assert.notEqual(dir,path.dirname(dir),'Cannot locate core module')
    dir=path.dirname(dir)
  }
  const mod=read(path.join(dir,'moon.mod'))
  assert(/^name\s*=\s*"moonbitlang\/core"/m.test(mod)&&/^license\s*=\s*"Apache-2.0"/m.test(mod))
  const version=mod.match(/^version\s*=\s*"([^"]+)"/m)[1]
  const license=read(path.join(dir,'LICENSE')),notice=read(path.join(dir,'NOTICE'))
  assert(license.includes('END OF TERMS AND CONDITIONS')&&notice.trim(),'Incomplete core license or NOTICE')
  return {version,license,notice}
}

function markup(){
  const {version,license,notice}=core('wasm-gc')
  assert.deepEqual(core('js'),{version,license,notice},'Rebuild WasmGC and JS with the same MoonBit toolchain')
  const escape=s=>s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;')
  return '<h2>moonbitlang/core · '+escape(version)+'</h2>'+
    '<p>Studio 内嵌了 <a href="https://github.com/moonbitlang/core" target="_blank" rel="noopener noreferrer">moonbitlang/core</a> 的编译代码。以下为该版本随附的许可与归属声明。</p>'+
    '<h3>NOTICE</h3><pre id="coreNotice">'+escape(notice)+'</pre>'+
    '<h3>LICENSE · Apache-2.0</h3><pre id="coreLicense">'+escape(license)+'</pre>'
}
module.exports={core,markup}

if(require.main===module){
  const dest=process.argv[2]
  const native=core('native')
  assert.deepEqual(native,core('wasm-gc'),'Rebuild CLI and Studio with the same core')
  assert(read(path.join(dest,'MoonEvo-Studio.html')).includes(markup()),'Rebuild Studio with current notices')
  const folder=path.join(dest,'third_party','moonbitlang-core')
  fs.mkdirSync(folder,{recursive:true})
  fs.writeFileSync(path.join(folder,'LICENSE'),native.license)
  fs.writeFileSync(path.join(folder,'NOTICE'),native.notice)
  fs.writeFileSync(path.join(folder,'VERSION'),native.version+'\n')
  fs.copyFileSync('NOTICE',path.join(dest,'NOTICE'))
}
