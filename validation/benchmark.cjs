// Run against the generated standalone report with local Edge.
const assert = require('node:assert/strict')
const {pathToFileURL} = require('node:url')
const {chromium} = require('playwright-core')

async function main(){
  const browser = await chromium.launch({channel:'msedge', headless:true})
  try {
    const page = await browser.newPage({offline:true})
    const errors = []
    page.on('pageerror', e=>errors.push(e.message))
    await page.goto(pathToFileURL(process.argv[2] || 'docs/benchmark.html').href)
    assert.equal(await page.locator('#sync tr').count(),6)
    for(const width of [1280,375]){
      await page.setViewportSize({width,height:900})
      assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width)
      for(const button of await page.locator('#tabs button').all()){
        await button.click()
        assert.equal(await button.getAttribute('aria-pressed'),'true')
        for(const key of ['peak_mib','compute_ms','prepare_ms','wall_ms']){
          await page.selectOption('#metric',key)
          assert.doesNotMatch(await page.innerText('#ratio'),/NaN|Infinity/)
          assert.equal(await page.locator('#bars .track').count(),2)
        }
      }
      const options=await page.locator('#case option').allTextContents()
      assert.equal(options.length,7)
      for(const label of options){
        await page.selectOption('#case',{label})
        assert.equal(await page.locator('#scores tbody tr').count(),label==='fr1 xyz mono'?10:12)
      }
      for(const key of ['stride-10','stride-20','pair']){
        await page.selectOption('#group',key)
        assert.equal(await page.locator('#teams tbody tr').count(),key==='pair'?4:9)
      }
      assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width)
    }
    assert.deepEqual(errors,[])
    console.log('Offline benchmark passed on desktop and mobile layouts')
  } finally { await browser.close() }
}
main().catch(e=>{console.error(e);process.exitCode=1})
