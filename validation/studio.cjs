// Offline smoke test. Requires playwright-core and Microsoft Edge.
const assert = require('node:assert/strict')
const {pathToFileURL} = require('node:url')
const {chromium} = require('playwright-core')

async function main(){
  const browser = await chromium.launch({channel:'msedge', headless:true})
  try {
    const p = await browser.newPage({offline:true})
    const errors = []
    p.on('pageerror', e=>errors.push(e.message))
    p.setDefaultTimeout(30000)
    await p.goto(pathToFileURL(process.argv[2] || 'out/MoonEvo-Studio.html').href)
    const done = ()=>p.locator('#status').filter({hasText:'计算完成'}).waitFor()
    await done()
    const width=()=>p.getAttribute('#widthGauge','aria-label')
    assert.match(await width(),/目标 2.16 m，实测 2.80 m/)
    await p.hover('#curve')
    assert.match(await p.innerText('#curveTip'),/s ·/)
    await p.locator('#slider').press('Home')
    assert.match(await width(),/目标 4.00 m，实测 4.00 m/)
    await p.click('#play')
    await p.waitForFunction(()=>Number(document.getElementById('slider').value)>=6)
    for(const rate of ['2','0.5']){
      const before=Number(await p.inputValue('#slider'))
      await p.selectOption('#rate',rate)
      assert.equal(await p.innerText('#play'),'暂停')
      await p.waitForFunction(i=>Number(document.getElementById('slider').value)>i,before)
    }
    await p.click('#play')
    const paused=await p.inputValue('#slider')
    await p.selectOption('#rate','1')
    assert.equal(await p.inputValue('#slider'),paused)
    assert.match(await p.innerText('#play'),/播放/)
    await p.click('[data-panel=compare]')
    await p.getByText(/4000 个共同样本/).waitFor()
    await p.click('#import')
    const locked = async expected=>{
      for(const id of ['format','tolerance_ns','offset_ns']){
        assert.equal(await p.isDisabled('#'+id),expected,id+' lock')
      }
      assert.equal(await p.isDisabled('#interpolate_ns'),false)
    }
    await locked(false)
    await p.setInputFiles('#config','examples/pair.json')
    await locked(true)
    await p.click('#clear')
    await locked(false)
    await p.setInputFiles('#reference','examples/reference.csv')
    await p.setInputFiles('#estimate','examples/estimate.csv')
    await p.setInputFiles('#config','examples/pair.json')
    await locked(true)
    await p.click('#start')
    await done()
    assert.match(await p.innerText('#status'),/201 帧/)
    await p.click('#import')
    await p.setInputFiles('#config',{name:'empty.json',mimeType:'application/json',buffer:Buffer.alloc(0)})
    await p.click('#start')
    await p.locator('#status').filter({hasText:'配置 JSON 为空'}).waitFor()
    await p.click('#import')
    await p.setInputFiles('#config',[])
    await locked(false)
    await p.click('#start')
    await done()
    assert.deepEqual(errors,[])
    console.log('Offline Studio smoke passed')
  } finally { await browser.close() }
}
main().catch(e=>{ console.error(e); process.exitCode=1 })
