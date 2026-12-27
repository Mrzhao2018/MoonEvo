// A failed or cancelled import must leave the old result usable, including
// annotations, thresholds, camera state and an algorithm-only workspace.
const assert=require('node:assert/strict')
const {chromium}=require('playwright-core')
const {pathToFileURL}=require('node:url')

async function main(){
  const browser=await chromium.launch({channel:'msedge',headless:true})
  const p=await browser.newPage({offline:true,viewport:{width:1366,height:850}})
  const errors=[]
  p.on('pageerror',e=>{errors.push(e.message);console.error(e.stack)})
  p.setDefaultTimeout(15000)
  const click=id=>p.click('#'+id)
  const file=(name,text)=>({name,mimeType:'text/plain',buffer:Buffer.from(text)})
  const message=(id,text)=>p.locator('#'+id).filter({hasText:text}).waitFor()
  const press=key=>p.keyboard.press(key)
  const noOverflow=async()=>{
    for(const width of [320,375,768,1366]){
      await p.setViewportSize({width,height:850})
      assert.ok(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1),'page overflow at '+width)
    }
  }
  try{
    await p.goto(pathToFileURL(process.argv[2]).href)
    await noOverflow()
    await click('tryCase');await p.click('[data-case=loop]')
    await p.waitForSelector('#raceView')
    await p.focus('#raceSeek');await press('Home');await press('Shift+ArrowRight')
    assert.equal(await p.inputValue('#raceSeek'),'10')
    await click('newTask')
    await p.click('[data-task=track]')
    await click('start')
    await message('inputMessage','参考和估计')
    assert.equal(await p.evaluate(()=>document.activeElement.id),'reference')
    await p.setInputFiles('#reference','examples/reference.csv')
    await message('fileState','还需估计')
    await p.setInputFiles('#estimate',file('bad.csv',[0xff,0xfe,0xfa]))
    await click('start')
    await message('inputMessage','bad.csv 无法按 UTF-8')
    await click('resume')
    assert.ok(await p.isVisible('#raceView'))
    assert.ok(await p.isEnabled('[data-work=paper]'))
    assert.equal(await p.inputValue('#raceSeek'),'10')
    // Hold a worker reply so the cancel button is tested independently of
    // CPU speed. The pending fit must not overwrite the existing result.
    await p.evaluate(()=>{
      const send=Worker.prototype.postMessage
      Worker.prototype.postMessage=function(){
        Worker.prototype.postMessage=send
        window.pendingFit=this
      }
    })
    await p.selectOption('#raceFit','sim3')
    await p.waitForFunction(()=>!!window.pendingFit)
    await click('abortImport')
    assert.equal(await p.inputValue('#raceFit'),'se3')
    assert.equal(await p.inputValue('#raceSeek'),'10')
    assert.ok(await p.isVisible('#raceView'))
    await click('raceImport')
    await p.setInputFiles('#raceRef','examples/tracks/truth.tum')
    await p.setInputFiles('#raceEst',[file('a.tum','malformed'),file('b.tum','malformed')])
    await p.selectOption('#raceDraftFit','none')
    await click('raceLoad')
    await message('raceError',/a\.tum.*第 1 行/)
    await press('Escape')
    assert.equal(await p.inputValue('#raceFit'),'se3')
    assert.equal(await p.inputValue('#raceSeek'),'10')
    await click('newTask');await p.click('[data-task=fleet]')
    await p.setInputFiles('#estimate','examples/estimate.csv')
    await message('fileState','已选 2 份')
    await click('start');await message('status','计算完成')
    await noOverflow()
    await p.focus('#slider')
    for(const [key,value] of [['Home',0],['ArrowRight',1],['Shift+ArrowRight',11],['Shift+ArrowLeft',1],['End',200],['ArrowRight',200]]){
      await press(key)
      assert.equal(await p.inputValue('#slider'),String(value))
    }
    await press('Home');await press('Space')
    await p.waitForFunction(()=>playing&&frame>0)
    await press('Space');assert.ok(await p.evaluate(()=>!playing))
    await press('?');await p.waitForSelector('#keyGuide')
    await press('Escape')
    await p.focus('#slider');await press('End')
    await p.focus('#eventLimit');await press('Home')
    assert.equal(await p.inputValue('#slider'),'200')
    await p.evaluate(()=>{
      restoreMarks([{name:'保留',kind:'issue',note:'',segment_ns:[data.time[1],data.time[5]]}],{saved:false})
      window.saved={original:data,yaw,pitch,zoom}
    })
    const preserved=async()=>assert.ok(await p.evaluate(()=>
      data===saved.original&&yaw===saved.yaw&&pitch===saved.pitch&&zoom===saved.zoom&&
      frame===200&&appliedThreshold===.1&&marksAtRisk()&&annotations[0]?.name==='保留'))
    await click('import')
    await p.setInputFiles('#estimate',file('bad.csv','invalid'))
    await click('start');await message('inputMessage',/bad\.csv.*第 1 行.*t_ns/)
    await preserved()
    await click('clear')
    await press('Escape')
    await preserved()
    // Delay one file read. A late callback must have no effect after Escape.
    await click('newTask')
    await p.setInputFiles('#reference','examples/reference.csv')
    await p.setInputFiles('#estimate','examples/estimate.csv')
    await p.evaluate(()=>{
      const f=files.get('reference')
      f.arrayBuffer=()=>new Promise(resolve=>{window.release=()=>resolve(new ArrayBuffer(0))})
    })
    await click('start');await p.waitForFunction(()=>!!window.release)
    await press('Escape')
    await p.evaluate(()=>window.release())
    await click('resume');await preserved()
    await click('projectButton')
    const archive=await p.evaluate(()=>{
      const x=structuredClone(activeInput())
      x.name='坏标注';x.note='';x.request.threshold_m='0.55'
      x.view.annotations[0].segment_ns=['1','2']
      return JSON.stringify({schema:projectSchema,runs:[x]})
    })
    await p.setInputFiles('#loadArchive',file('session.json',archive))
    p.once('dialog',dialog=>dialog.accept())
    await p.click('.restore');await message('projectStatus','端点')
    await press('Escape');await preserved()
    assert.deepEqual(errors,[])
    console.log('Offline import recovery, playhead shortcuts and narrow layouts passed')
  }finally{await browser.close()}
}
main().catch(e=>{console.error(e);process.exitCode=1})
