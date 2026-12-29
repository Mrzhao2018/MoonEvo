// Check the offline dashboard against the exported per-flight rows, including missing data.
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const { pathToFileURL } = require('node:url')
const { chromium } = require('playwright-core')

async function main(dir) {
  const browser = await chromium.launch({channel:'msedge',headless:true})
  try {
    const page = await browser.newPage({offline:true,viewport:{width:1320,height:980}})
    const errors = []
    page.on('pageerror', e => errors.push(e.message))
    page.setDefaultTimeout(10000)
    await page.goto(pathToFileURL(path.join(dir,'index.html')).href)
    const names = await page.locator('.pick').allTextContents()
    assert.ok(names.length)
    await page.click('a[href="reliability.html"]')
    await page.waitForSelector('#flight')
    assert.deepEqual(await page.locator('#flight option').allTextContents(),names)
    for (const name of names) {
      await page.selectOption('#flight',name)
      await page.waitForFunction(n=>document.getElementById('csv').getAttribute('href')===n+'/reliability.csv',name)
      // All exported fields are numeric or constrained identifiers without commas.
      const lines = fs.readFileSync(path.join(dir,name,'reliability.csv'),'utf8').trim().split(/\r?\n/)
      const keys = lines.shift().split(',')
      const rows = lines.map(line=>Object.fromEntries(line.split(',').map((v,i)=>[keys[i],v])))
      const scored = rows.filter(r=>r.scored==='1')
      assert.equal(await page.isDisabled('#peak'),scored.length===0)
      if (scored.length) {
        const peak = scored.reduce((a,b)=>+a.delta_m >= +b.delta_m?a:b)
        assert.equal(await page.innerText('#time'),(+peak.t_ns/1e9).toFixed(1)+' s')
        assert.equal(await page.innerText('#robots [aria-pressed=true]'),peak.robot_id.slice(-1)+' 号机')
        assert.equal(await page.innerText('#cooperative'),(+peak.cooperative_error_m*100).toFixed(1)+' cm')
        assert.equal(await page.innerText('#independent'),(+peak.anchors_error_m*100).toFixed(1)+' cm')
      } else {
        assert.equal(await page.innerText('#cooperative'),'—')
      }
      for (let i=0; i<3; i++) {
        await page.locator('#robots button').nth(i).click()
        const own = rows.filter(r=>r.robot_id==='ifo00'+(i+1))
        const counts = ['ONE_SIDED','WEAK_XY','HEIGHT'].map(k=>own.filter(r=>r.flags.split('|').includes(k)).length)
        counts.push(own.filter(r=>r.regression_10cm==='1').length)
        assert.deepEqual((await page.locator('.key b').allTextContents()).map(Number),counts)
        await page.press('#plot','Home')
        await page.press('#plot','ArrowRight')
        assert.equal(await page.innerText('#time'),(+own[1].t_ns/1e9).toFixed(1)+' s')
      }
    }
    await page.setViewportSize({width:390,height:844})
    assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth))
    assert.deepEqual(errors,[])
    console.log('MILUV reliability dashboard verified offline for '+names.length+' flights')
  } finally {
    await browser.close()
  }
}

main(process.argv[2]).catch(e=>{ console.error(e); process.exitCode=1 })
