const assert=require('node:assert/strict')
const fs=require('node:fs')
const {chromium}=require('playwright-core')
const {pathToFileURL}=require('node:url')
async function main(){
  const browser=await chromium.launch({channel:'msedge',headless:true})
  const p=await browser.newPage({offline:true,viewport:{width:1366,height:900}})
  const errors=[]
  p.on('pageerror',e=>{errors.push(e.message);console.error(e.stack)})
  p.setDefaultTimeout(12000)
  try{
    await p.goto(pathToFileURL(process.argv[2]).href)
    const open=()=>p.click('#projectButton')
    const close=()=>p.click('#projects [data-close]')
    const ready=()=>p.locator('#status').filter({hasText:'计算完成'}).waitFor()
    async function add(name){
      await open()
      await p.fill('#projectName',name)
      await p.fill('#projectNote','参数 A <img src=x>')
      await p.click('#addRun')
      assert.match(await p.innerText('#projectStatus'),/已加入/)
      assert.equal(await p.locator('#runList img').count(),0)
    }
    const load=async input=>{
      await p.setInputFiles('#loadArchive',input)
      await p.waitForFunction(()=>!projectBusy)
    }
    async function save(){
      const [download]=await Promise.all([p.waitForEvent('download'),p.click('#saveArchive')])
      return JSON.parse(fs.readFileSync(await download.path(),'utf8'))
    }
    const json=(name,content)=>({name,mimeType:'application/json',buffer:Buffer.from(JSON.stringify(content))})
    const marks=[
      {name:'偏离',kind:'issue',note:'逐帧核对',segment_ns:['500000000','1500000000']},
      {name:'观察点',kind:'other',note:'',segment_ns:['750000000','750000000']}
    ]
    async function recheck(value){
      await p.fill('#eventLimit',String(value))
      await p.click('#recheck')
      await p.waitForFunction(v=>data?.summary.threshold_m===v,value)
    }
    async function drop(id,n){
      await p.locator('#'+id).evaluate((input,n)=>{
        const transfer=new DataTransfer()
        for(let i=0;i<n;i++)transfer.items.add(new File(['0 0 0 0 0 0 0 1'],'extra'+i+'.tum'))
        input.parentElement.dispatchEvent(new DragEvent('drop',{dataTransfer:transfer,bubbles:true,cancelable:true}))
      },n)
    }
    await open()
    assert.ok(await p.isHidden('#capture'))
    await close()
    for(const [i,est] of ['estimate','reference'].entries()){
      if(i)await p.click('#newTask')
      await p.click('[data-task=fleet]')
      await p.setInputFiles('#reference','examples/reference.csv')
      await p.setInputFiles('#estimate','examples/'+est+'.csv')
      await p.setInputFiles('#config','examples/pair.json')
      await p.click('#start');await ready()
      await p.click('#next')
      if(!i){
        // Draft a self-comparison, then return without submitting it.
        await p.selectOption('#eventFilter','B')
        await p.click('#orbit')
        await p.click('#newTask')
        await drop('estimate',2)
        assert.ok(await p.isVisible('#inputs .fileError:not(:empty)'))
        await p.click('#start')
        assert.ok(await p.isVisible('#startPage'))
        await p.setInputFiles('#estimate','examples/reference.csv')
        await p.click('#resume')
        await recheck(.05)
        assert.match(await p.innerText('#status'),/reference.csv → estimate.csv/)
        assert.equal(await p.inputValue('#slider'),'1')
        assert.equal(await p.inputValue('#eventFilter'),'B')
        assert.equal(await p.getAttribute('#orbit','aria-pressed'),'true')
        assert.equal(await p.locator('#eventList>div').count(),1)
        const stats=await p.evaluate(()=>data.summary)
        assert.equal(stats.events.length,2)
        assert.ok(Math.abs(stats.metrics['raw:team'].rmse-.1)<1e-10)
        assert.equal(await p.evaluate(()=>files.get('estimate').name),'reference.csv')
        await p.click('[data-work=paper]')
        assert.match(await p.innerText('#paperText'),/原始跟踪阈值 0\.05 m/)
        await p.click('[data-panel=formation]')
        await p.click('#sliceOpen')
        await p.waitForSelector('#sliceResult')
        await p.fill('#sliceFirst','11')
        await p.fill('#sliceLast','31')
        await p.click('#sliceGo')
        await p.waitForSelector('#sliceResult')
        await p.click('#sliceDialog [data-close]')
        await p.evaluate(items=>restoreMarks(items),marks)
        await p.click('[data-panel=matrix]')
        await p.selectOption('#pairType','position')
        await p.click('#grid button[aria-label^="B → A"]')
        assert.match(await p.innerText('#pairName'),/B → A/)
      }else{
        assert.deepEqual(await p.evaluate(()=>exportMarks()),[])
        await p.click('#newTask')
        await p.click('#resetFiles')
        await p.click('#resume')
        await recheck(.1)
        assert.equal(await p.evaluate(()=>files.size),0)
        assert.equal(await p.evaluate(()=>data.summary.metrics['raw:team'].rmse),0)
        await p.click('[data-panel=path]')
        await p.selectOption('#series','shared:B')
      }
      await add('编队 '+i);await close()
    }
    await p.click('#newTask')
    await p.click('[data-task=multi]')
    await p.setInputFiles('#raceRef','examples/tracks/truth.tum')
    await p.setInputFiles('#raceEst',['examples/tracks/full.tum','examples/tracks/partial.tum'])
    await drop('raceRef',2)
    await p.click('#raceLoad')
    assert.ok(await p.isVisible('#raceDialog .fileError:not(:empty)'))
    assert.equal(await p.evaluate(()=>el('raceRef').files.length),0)
    await p.setInputFiles('#raceRef','examples/tracks/truth.tum')
    await p.click('#raceLoad')
    await p.waitForSelector('#raceView')
    await p.selectOption('#raceFit','sim3')
    await p.waitForSelector('#raceView')
    await p.evaluate(()=>startRace(['1000000000','6000000000']))
    await p.waitForSelector('#raceView')
    await p.selectOption('#raceMetric','raw_m')
    await p.evaluate(()=>raceJump(2))
    const scores=await p.innerText('#raceScores')
    await add('对比')
    await p.fill('#archiveTitle','同路段实验')
    const doc=await save()
    assert.equal(doc.runs.length,3)
    assert.ok(doc.runs[0].request.config)
    assert.equal(doc.runs[0].request.threshold_m,'0.05')
    assert.equal(doc.runs[0].names.estimate,'estimate.csv')
    assert.deepEqual(doc.runs[0].view.segment_ns,['500000000','1500000000'])
    assert.deepEqual(doc.runs[0].view.annotations,marks)
    assert.equal(doc.runs[0].view.panel,'matrix')
    assert.equal(doc.runs[0].view.pairKey,'B|A')
    assert.equal(doc.runs[0].view.pairType,'position')
    assert.equal(doc.runs[1].view.panel,'path')
    assert.equal(doc.runs[1].view.annotations,undefined)
    assert.equal(doc.runs[2].view.annotations,undefined)
    assert.equal(doc.runs[1].view.segment_ns,undefined)
    assert.equal(doc.runs[1].names.estimate,'reference.csv')
    assert.equal(doc.runs[2].request.eval_ns.length,2)
    await p.reload();await open()
    assert.equal(await p.locator('#runList article').count(),0)
    await load([json('ok.json',doc),json('bad.json',{schema:'unknown'})])
    assert.match(await p.innerText('#projectStatus'),/版本/)
    assert.equal(await p.locator('#runList article').count(),0)
    const corrupt=json('bad-encoding.json',doc)
    corrupt.buffer[corrupt.buffer.indexOf('偏离')]=0xff
    await load([json('ok.json',doc),corrupt])
    assert.match(await p.innerText('#projectStatus'),/UTF-8/)
    assert.equal(await p.locator('#runList article').count(),0)
    const [a,b]=marks
    for(const annotations of [null,[{...a,name:' '}],[{...a,name:'x'.repeat(41)}],
      [{...a,kind:'unexpected'}],[{...a,note:'x'.repeat(241)}],[a,{...b,name:' 偏离 '}],
      [a,{...b,segment_ns:['0500000000','1500000000']}],[{...a,segment_ns:['2','1']}],
      [{...a,segment_ns:[0,'1']}],[{...a,segment_ns:['0','9223372036854775808']}],
      Array.from({length:33},(_,i)=>({...a,name:String(i),segment_ns:[String(i),String(i)]}))]){
      const run=doc.runs[0]
      await load(json('invalid.json',{...doc,runs:[doc.runs[1],{...run,view:{...run.view,annotations}}]}))
      assert.match(await p.innerText('#projectStatus'),/标注/)
      assert.equal(await p.locator('#runList article').count(),0)
    }
    // Normalization must not preserve injected fields or references to the caller's array.
    assert.deepEqual(await p.evaluate(items=>{
      const clean=readMarks(items)
      items[0].segment_ns[0]='0'
      return clean
    },[{...a,name:' 偏离 ',unexpected:'ignored'},b]),marks)
    await load(json('project.json',doc))
    assert.equal(await p.inputValue('#archiveTitle'),'同路段实验')
    assert.equal(await p.locator('#runList article').count(),3)
    assert.match(await p.locator('#runList article').first().innerText(),/2 条标注/)
    await p.setViewportSize({width:375,height:812})
    assert.ok(await p.evaluate(()=>projects.scrollWidth<=projects.clientWidth+1))
    await p.setViewportSize({width:1366,height:900})
    await p.locator('.restore').nth(2).click()
    await p.waitForSelector('#raceView')
    assert.equal(await p.inputValue('#raceMetric'),'raw_m')
    assert.equal(await p.inputValue('#raceFit'),'sim3')
    assert.equal(await p.evaluate(()=>race.i),2)
    assert.equal(await p.innerText('#raceScores'),scores)
    await open()
    await p.locator('.restore').nth(1).click();await ready()
    assert.deepEqual(await p.evaluate(()=>exportMarks()),[])
    assert.equal(await p.getAttribute('[data-panel=path]','aria-pressed'),'true')
    assert.equal(await p.inputValue('#series'),'shared:B')
    await open()
    await p.locator('.restore').first().click();await ready()
    assert.equal(await p.inputValue('#slider'),'1')
    assert.ok(await p.isVisible('#matrix'))
    assert.equal(await p.inputValue('#pairType'),'position')
    assert.match(await p.innerText('#pairName'),/B → A/)
    assert.equal(await p.innerText('#current'),'20.00 cm')
    assert.deepEqual(await p.evaluate(()=>exportMarks()),marks)
    assert.equal(await p.evaluate(()=>files.get('config').name),'pair.json')
    assert.match(await p.innerText('#sliceRange'),/21 帧/)
    await p.click('#sliceOpen')
    await p.waitForSelector('#sliceResult')
    assert.equal(await p.inputValue('#sliceFirst'),'11')
    assert.equal(await p.inputValue('#sliceLast'),'31')
    await p.click('#sliceDialog [data-close]')
    assert.equal(await p.evaluate(()=>data.summary.events.length),2)
    await open()
    const batch=async list=>{
      await p.setInputFiles('#batchFiles',list)
      await p.waitForFunction(()=>!projectBusy)
    }
    await batch(['examples/reference.csv','examples/tracks/full.tum'])
    assert.equal(await p.locator('#runList article').count(),3)
    await batch(['examples/reference.csv','examples/estimate.csv'])
    assert.equal(await p.locator('#runList article').count(),5)
    assert.ok(await p.evaluate(()=>library.slice(3).every(run=>!run.view.segment_ns&&!run.view.annotations)))
    await p.check('#savedRun0');await p.check('#savedRun1')
    await p.click('#compareRuns')
    await p.waitForSelector('#bench')
    assert.deepEqual(await p.evaluate(()=>pinned.map(x=>x.label)),['编队 0','编队 1'])
    await open()
    p.once('dialog',d=>d.accept())
    await p.click('#emptyProject')
    assert.equal(await p.locator('#runList article').count(),0)
    const old=doc.runs[0]
    await load(json('bad-matrix.json',{...doc,runs:[{...old,view:{...old.view,pairType:'unknown'}}]}))
    assert.match(await p.innerText('#projectStatus'),/矩阵/)
    assert.equal(await p.locator('#runList article').count(),0)
    await load(json('legacy.json',{...doc,runs:[{...old,view:{...old.view,panel:undefined,pairKey:undefined,pairType:undefined}}]}))
    await p.locator('.restore').first().click();await ready()
    assert.equal(await p.getAttribute('[data-panel=formation]','aria-pressed'),'true')
    assert.equal(await p.inputValue('#slider'),'1')

    // Reproduce a v1.0.0 Studio export (d2e2e88) with the bundled TUM files.
    // Its view predates panel, segment and annotation fields.
    const tum=name=>fs.readFileSync('examples/tracks/'+name,'utf8')
    const legacy={
      schema:'moonevo.project/1',studio:'MoonEvo Studio · v1.0.0',title:'旧版离线复算',
      runs:[{
        type:'track',name:'单轨迹',note:'旧版档案 单轨迹',
        names:{reference:'truth.tum',estimate:'partial.tum'},
        request:{reference:tum('truth.tum'),estimate:tum('partial.tum'),format:'tum',
          estimate_format:'tum',alignment:'sim3',offset_ns:'0',tolerance_ns:'0',
          rotation:'',sync_mode:'',interpolate_ns:'',threshold_m:'0.1'},
        view:{index:2,metric:'sim3:A',member:'A',limit:''}
      }]
    }
    async function restoreTrack(archive){
      await p.reload();await open()
      await load(json('track.moonevo.json',archive))
      assert.equal(await p.inputValue('#archiveTitle'),legacy.title)
      await p.locator('.restore').click();await ready()
      assert.equal(await p.inputValue('#slider'),'2')
      assert.equal(await p.inputValue('#series'),'sim3:A')
      assert.deepEqual(await p.evaluate(()=>exportMarks()),[])
      await p.click('#qualityOpen')
      assert.match(await p.innerText('#qRate'),/6 \/ 7/)
      await p.click('#qJump')
      assert.equal(await p.inputValue('#slider'),'3')
    }
    await restoreTrack(legacy)
    await open()
    const saved=await save()
    assert.deepEqual(saved,{...legacy,studio:doc.studio})
    await restoreTrack(saved)
    // Older Studio versions could split an emoji while appending a duplicate
    // suffix. Recover the saved name and keep new exports readable on reopen.
    const a57='A'.repeat(57),b59='B'.repeat(59),title='C'.repeat(63)
    const labels=[a57+'🚁',a57+'🚁',a57+'\uD83D (3)',b59+'🚁',b59+'🚁']
    const oldLabels={...legacy,title:title+'🚁',runs:labels.map(name=>({...legacy.runs[0],name}))}
    await p.reload();await open()
    await p.evaluate(()=>{String.prototype.toWellFormed=undefined})
    await load(json('emoji.json',oldLabels))
    const recovered=await save()
    assert.equal(recovered.title,title)
    assert.deepEqual(recovered.runs.map(r=>r.name),
      [a57+'🚁',a57+'🚁 (2)',a57+'\uFFFD (3)',b59+'🚁',b59+' (2)'])
    await p.reload();await open()
    await load(json('recovered.json',recovered))
    assert.deepEqual(await save(),recovered)
    assert.deepEqual(errors,[])
    console.log('Offline projects passed')
  }catch(e){
    console.error(await p.innerText('#projectStatus'),await p.innerText('#compareState'),await p.innerText('#raceState'))
    throw e
  }finally{await browser.close()}
}
main().catch(e=>{console.error(e);process.exitCode=1})
