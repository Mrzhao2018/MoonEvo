const {chromium}=require('playwright-core')
const assert=require('node:assert/strict')
const {pathToFileURL}=require('node:url')
async function main(){
  const browser=await chromium.launch({channel:'msedge',headless:true})
  try{
    const p=await browser.newPage({offline:true,viewport:{width:1440,height:1024}})
    const errors=[]
    p.on('pageerror',e=>{errors.push(e.message);console.error(e.stack)})
    await p.goto(pathToFileURL(process.argv[2]).href)
    await p.locator('#status').filter({hasText:'计算完成'}).waitFor()
    const ready=async()=>{
      await p.waitForFunction(()=>!document.querySelector('#raceView').hidden||document.querySelector('#raceState').classList.contains('error'),null,{timeout:12000})
      assert.equal(await p.isVisible('#raceView'),true,await p.innerText('#raceState'))
    }
    await p.click('[data-work=race]')
    await ready()
    console.log(await p.innerText('#raceState'))
    if(process.env.RACE_SHOT)await p.screenshot({path:process.env.RACE_SHOT,fullPage:true})
    if(await p.inputValue('#raceExample')==='kitti'){
      assert.match(await p.innerText('#raceScores'),/1.3034/)
      await p.selectOption('#raceExample','loop')
      await ready()
    }
    assert.match(await p.innerText('#raceSupport'),/436/)
    await p.selectOption('#raceFit','sim3')
    await ready()
    assert.match(await p.innerText('#raceScores'),/90.6%/)
    await p.click('#race3d')
    await p.click('#raceSeries')
    await p.click('#racePlay')
    const i=Number(await p.inputValue('#raceSeek'))
    await p.waitForFunction(i=>Number(document.querySelector('#raceSeek').value)>i,i)
    await p.click('#racePlay')
    await p.click('#raceImport')
    const file=name=>'examples/tracks/'+name+'.tum'
    await p.setInputFiles('#raceRef',file('truth'))
    await p.setInputFiles('#raceEst',['full','partial'].map(file))
    await p.click('#raceLoad')
    await p.locator('#raceDialog').waitFor({state:'hidden',timeout:5000})
    await ready()
    assert.match(await p.innerText('#raceSupport'),/6 \/ 7/)
    await p.selectOption('#raceMetric','rpe_m')
    assert.match(await p.innerText('#raceSupport'),/4 \/ 6/)
    const pending=p.waitForEvent('download')
    await p.click('#raceSave')
    const doc=JSON.parse(require('node:fs').readFileSync(await (await pending).path(),'utf8'))
    assert.deepEqual(doc.metrics.rpe_m.common_indices,[1,2,5,6])
    for(const width of [375,768,1130]){
      await p.setViewportSize({width,height:900})
      assert.equal(await p.evaluate(()=>document.documentElement.scrollWidth),width)
    }
    await p.click('[data-panel=formation]')
    assert.equal(await p.inputValue('#slider'),'92')
    assert.deepEqual(errors,[])
    console.log('Offline comparison passed')
  }finally{await browser.close()}
}
main().catch(e=>{console.error(e);process.exitCode=1})
