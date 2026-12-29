// Exercise lazy loading from a Pages-style subdirectory using only built assets.
const assert=require('node:assert/strict')
const {once}=require('node:events')
const fs=require('node:fs')
const http=require('node:http')
const path=require('node:path')
const {gunzipSync}=require('node:zlib')
const {chromium}=require('playwright-core')
const flights=require('../examples/miluv/flights/index.json')

// The first missing mocap tick is 12.3 s, between two valid frames.
// Advance the browser clock once per paint so 2x playback can miss it entirely.
async function checkShortGaps(page){
  const pause=page.locator('#miluvPauseGaps'),seek=page.locator('#miluvSeek')
  const notice=page.locator('#miluvGapNotice')
  const play=()=>page.click('#miluvPlay')
  async function atGap(){
    assert.equal(await seek.inputValue(),'9')
    assert.match(await page.innerText('#miluvPlay'),/播放/)
    assert.ok(await page.isVisible('#miluvObservation'))
    assert.match(await page.innerText('#miluvReason'),/动捕/)
    for(const id of ['A','B'])assert.equal(await page.innerText('#miluv'+id),'—')
  }
  await page.clock.pauseAt(new Date(Date.now()+60000))
  assert.equal(await pause.isChecked(),false)
  await page.selectOption('#miluvSpeed','2')
  await seek.fill('8')
  await play()
  await page.clock.fastForward(60)
  assert.equal(await seek.inputValue(),'9')
  assert.ok(await page.isHidden('#miluvObservation'))
  assert.ok(await notice.isVisible())
  assert.match(await notice.innerText(),/定格.*12\.2/)
  assert.equal(await page.innerText('#miluvA'),'—')
  assert.ok(await page.isDisabled('#miluvInspectA'))
  await page.clock.fastForward(100)
  await page.selectOption('#miluvSpeed','0.25')
  await page.clock.fastForward(3700)
  assert.ok(Number(await seek.inputValue())>9)
  assert.ok(await notice.isVisible())
  assert.match(await notice.innerText(),/12\.3/)
  assert.match(await notice.innerText(),/动捕/)
  await page.click('#miluvGapReview')
  await atGap()

  // A delayed animation callback jumps from 12.2 to 12.4 s. Pause must
  // catch the crossed gap once, then let playback resume past it.
  await seek.fill('8')
  await pause.check()
  await page.selectOption('#miluvSpeed','2')
  await play()
  await page.clock.fastForward(125)
  await atGap()
  await play()
  await page.clock.fastForward(125)
  assert.ok(Number(await seek.inputValue())>9)
  await pause.uncheck()
  // Cross all of the next single-frame gap in one paint.
  await seek.fill('35') // 14.9 s
  await play()
  await page.clock.fastForward(125)
  assert.equal(await seek.inputValue(),'37')
  assert.ok(await notice.isVisible())
  assert.match(await notice.innerText(),/15\.0/)
  // A slow paint covers three short gaps. Return to the first, not the
  // nearest scored sample or the last interruption in the burst.
  await seek.fill('319') // 43.3 s
  await play()
  await page.clock.fastForward(775)
  assert.match(await notice.innerText(),/3 段缺口/)
  await page.click('#miluvGapReview')
  assert.equal(await seek.inputValue(),'320')
  // Don't lose the final interruption if the next paint ends playback.
  await seek.fill('1885') // 199.9 s
  await play()
  await page.clock.fastForward(180)
  assert.equal(await seek.inputValue(),'1888')
  assert.match(await notice.innerText(),/200\.0/)
  assert.ok(await notice.isVisible())
  await page.clock.resume()
}

async function main(html){
  const base='/MoonEvo/',assets=new Map()
  assert.equal(flights.length,15)
  assert.equal(flights.filter(f=>!f.valid).length,4)
  for(const {file} of flights){
    assert.match(file,/^[a-zA-Z0-9_]+\.[a-f0-9]{12}\.bin$/)
    assets.set(base+'miluv/'+file,path.join(path.dirname(html),'miluv',file))
  }
  const server=http.createServer((req,res)=>{
    const index=req.url===base+'index.html'
    const file=index?html:assets.get(req.url)
    if(!file||req.method!=='GET')return res.writeHead(404).end()
    fs.readFile(file,(err,bytes)=>{
      if(err)return res.writeHead(404).end()
      res.setHeader('Content-Type',index?'text/html; charset=utf-8':'application/octet-stream')
      res.end(bytes)
    })
  })
  let browser
  try{
    server.listen(0,'127.0.0.1')
    await once(server,'listening')
    const url='http://127.0.0.1:'+server.address().port+base+'index.html'
    browser=await chromium.launch({channel:'msedge',headless:true})
    const page=await browser.newPage({viewport:{width:1366,height:900}})
    await page.clock.install()
    const errors=[],requests=[]
    page.on('pageerror',e=>errors.push(e.message))
    page.on('request',r=>{
      const name=new URL(r.url()).pathname
      if(name.endsWith('.bin'))requests.push(name)
    })
    page.setDefaultTimeout(30000)
    async function ready(flight){
      const board='#miluvLab[open] #miluvBoard'+(flight?'[data-flight="'+flight+'"]':'')
      await page.waitForSelector(board+':visible, #miluvRetry:visible')
      assert.ok(await page.isVisible(board),flight+' '+await page.innerText('#miluvMessage'))
      await page.waitForFunction(()=>document.getElementById('miluvLoading').hidden)
    }
    await page.goto(url)
    assert.deepEqual(requests,[])
    await page.click('#openMiluv')
    await ready()
    assert.equal(await page.getAttribute('#miluvSeek','max'),'279')
    assert.deepEqual(requests,[])
    for(const entry of flights){
      const {flight,valid,air_ticks,file}=entry
      await page.evaluate(name=>{location.hash='#miluv/'+name},flight)
      await ready(flight)
      assert.ok(await page.isHidden('#miluvGapNotice'),flight)
      assert.deepEqual(requests.splice(0),[base+'miluv/'+file],flight)
      assert.equal(await page.getAttribute('#miluvSeek','max'),String(air_ticks-1),flight)
      assert.equal(await page.isDisabled('#miluvDownload'),!valid,flight)
      if(!valid){
        assert.ok(await page.isVisible('#miluvObservation'),flight)
        continue
      }
      for(const metric of ['Position','Separation']){
        const gain=entry[metric.toLowerCase()].toFixed(2)+'%'
        assert.ok((await page.innerText('#miluvPooled'+metric)).includes(gain),flight+' '+metric)
      }
      if(flight==='default_3_random3_2')await checkShortGaps(page)
    }
    // Fresh navigation must restore the requested instant and robot, not just the scene.
    const flight='noAprilTags_3_random3_2b'
    const file=flights.find(f=>f.flight===flight).file
    const sample=JSON.parse(gunzipSync(fs.readFileSync(assets.get(base+'miluv/'+file))))
    const row=sample.rows.find(([t,id])=>t===185&&id===3)
    await page.goto('about:blank')
    await page.goto(url+'#miluv/'+flight+'?time=185.0&id=3')
    await ready(flight)
    assert.match(await page.innerText('#miluvTime'),/185\.0/)
    for(const [i,key] of ['A','B'].entries())
      assert.equal((await page.innerText('#miluv'+key)).trim(),(100*row[8+i]).toFixed(2))
    const risk=await page.innerText('#miluvRisk')
    assert.ok(risk.includes('单侧')&&risk.includes('几何'),risk)
    assert.deepEqual(errors,[])
    console.log('MILUV atlas verified: lazy loading, 11 scored flights, 4 observation-only flights, single-frame gap playback and 185 s deep link')
  }finally{
    server.close()
    await browser?.close()
  }
}
main(process.argv[2]).catch(e=>{console.error(e);process.exitCode=1})
