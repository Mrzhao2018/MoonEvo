// Replay the generated MILUV project offline, comparing actual UI exports to the CLI.
const assert=require('node:assert/strict')
const fs=require('node:fs')
const path=require('node:path')
const {pathToFileURL}=require('node:url')
const {chromium}=require('playwright-core')

async function main(html,dir){
  const names=['Anchors','Cooperative']
  const cli=names.map(name=>JSON.parse(fs.readFileSync(path.join(dir,name.toLowerCase(),'summary.json'),'utf8')))
  const close=(a,b,key)=>assert.ok(Number.isFinite(a)&&Number.isFinite(b)&&Math.abs(a-b)<1e-8,key)
  const browser=await chromium.launch({channel:'msedge',headless:true})
  const page=await browser.newPage({offline:true,viewport:{width:1366,height:900}})
  const errors=[]
  page.on('pageerror',e=>errors.push(e.message))
  page.setDefaultTimeout(15000)
  async function download(selector){
    const [file]=await Promise.all([page.waitForEvent('download'),page.click(selector)])
    return JSON.parse(fs.readFileSync(await file.path(),'utf8'))
  }
  try{
    await page.goto(pathToFileURL(html).href)
    await page.click('#projectButton')
    await page.setInputFiles('#loadArchive',path.join(dir,'miluv.moonevo.json'))
    const runs=page.locator('#runList article')
    await runs.nth(1).waitFor()
    assert.deepEqual(await runs.locator('strong').allTextContents(),names)
    for(const [i,ref] of cli.entries()){
      await runs.nth(i).locator('.restore').click()
      await page.waitForSelector('#projects',{state:'hidden'})
      assert.equal(await page.inputValue('#series'),'raw:ifo001')
      assert.equal(await page.inputValue('#slider'),'0')
      await page.click('#export')
      const report=await download('#json')
      await page.click('#downloads [data-close]')
      assert.equal(report.config.alignment,'none')
      assert.deepEqual([report.frames,report.complete],[280,280])
      const keys=Object.keys(ref.metrics).filter(k=>/^(raw|distance_abs):/.test(k))
      assert.equal(keys.length,7)
      for(const key of keys){
        assert.equal(report.metrics[key].valid,ref.metrics[key].valid)
        close(report.metrics[key].rmse,ref.metrics[key].rmse,names[i]+' '+key)
      }
      await page.click('#projectButton')
    }
    await page.check('#savedRun0')
    await page.check('#savedRun1')
    await page.click('#compareRuns')
    await page.waitForSelector('#bench')
    const comparison=await download('#saveCompare')
    assert.deepEqual(comparison.labels,names)
    assert.deepEqual(comparison.rows.map(r=>r.metric).sort(),['raw:ifo001','raw:ifo002','raw:ifo003'])
    const start=BigInt(cli[0].evaluation_start_ns)
    const times=Array.from({length:280},(_,i)=>String(start+BigInt(i)*100000000n))
    for(const row of comparison.rows){
      assert.equal(row.common,280)
      assert.deepEqual(row.times_ns,times)
      for(const [i,ref] of cli.entries())close(row.runs[i].rmse,ref.metrics[row.metric].rmse,row.metric)
    }
    assert.deepEqual(errors,[])
    console.log('Offline MILUV project verified: 2 runs, 3 robots, 280 common frames')
  }finally{await browser.close()}
}
main(process.argv[2],process.argv[3]).catch(e=>{console.error(e);process.exitCode=1})
