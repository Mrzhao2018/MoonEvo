// Verify the actual Pages bundle, including #miluv, with networking disabled.
const assert=require('node:assert/strict')
const fs=require('node:fs')
const {pathToFileURL}=require('node:url')
const {chromium}=require('playwright-core')
const sample=require('../examples/miluv/sample.json')
const record=require('../docs/miluv-localization.json')

// Compute the instantaneous values from the distributed positions. The CLI
// regression record independently supplies the aggregate improvements.
function positions(text){
  const [header,...rows]=text.trim().split(/\r?\n/)
  assert.equal(header,'t_ns,robot_id,x,y,z')
  assert.equal(rows.length,840)
  return rows.map((line,i)=>{
    const [time,robot,...xyz]=line.split(',')
    assert.equal(+time,16e9+Math.floor(i/3)*1e8)
    assert.equal(robot,'ifo00'+(1+i%3))
    return xyz.map(Number)
  })
}
const truth=positions(sample.reference)
const estimates=sample.runs.map(r=>positions(r.request.estimate))
const distance=(a,b)=>Math.hypot(...a.map((v,i)=>v-b[i]))
function errorAt(estimate,frame,metric,id){
  const first=frame*3
  const [i,j]=[[0,1],[0,2],[1,2]][id]
  const spacing=xyz=>distance(xyz[first+i],xyz[first+j])
  return metric==='position'?distance(truth[first+id],estimate[first+id])
    :Math.abs(spacing(truth)-spacing(estimate))
}
const cm=metres=>(metres*100).toFixed(2)

async function main(html){
  const url=pathToFileURL(html).href
  const browser=await chromium.launch({channel:'msedge',headless:true})
  try{
    const p=await browser.newPage({offline:true,viewport:{width:1366,height:900}})
    const errors=[]
    p.on('pageerror',e=>errors.push(e.message))
    p.setDefaultTimeout(20000)
    const seek=p.locator('#miluvSeek')
    const playhead=async()=>Number(await seek.inputValue())
    const choose=i=>p.click('[data-mi-id="'+i+'"]')
    async function values(metric,id){
      const frame=await playhead()
      assert.ok((await p.innerText('#miluvTime')).includes((16+frame/10).toFixed(1)))
      for(const [index,selector] of ['#miluvA','#miluvB'].entries()){
        assert.equal((await p.innerText(selector)).trim(),cm(errorAt(estimates[index],frame,metric,id)),
          selector+' '+metric+' '+id+' at frame '+frame)
      }
    }
    async function inspect(mode,metric){
      const index=await seek.inputValue()
      await p.click('#miluvInspect'+(mode?'B':'A'))
      await p.locator('#status').filter({hasText:'计算完成'}).waitFor()
      assert.ok(await p.isHidden('#miluvLab'))
      assert.equal(await p.inputValue('#series'),metric)
      assert.equal(await p.inputValue('#slider'),index)
      assert.ok((await p.innerText('#status')).includes(sample.runs[mode].names.estimate))
    }
    async function board(){
      await p.waitForSelector('#miluvLab[open] #miluvBoard')
      for(const [name,key] of [['Position','position'],['Separation','separation']]){
        const stats=record.comparison[key]
        const summary=await p.innerText('#miluvPooled'+name)
        assert.ok(summary.includes(stats.reduction_percent.toFixed(2)+'%'),summary)
        assert.equal(await p.innerText('#miluv'+name+'Values'),
          cm(stats.anchors_rmse_m)+' → '+cm(stats.cooperative_rmse_m))
      }
      for(const id of ['#miluvLab','#miluvBoard']){
        assert.ok(await p.locator(id).evaluate(e=>e.scrollWidth<=e.clientWidth+1),id+' overflows')
      }
      for(const id of ['#miluvMap','#miluvChart']){
        await p.waitForFunction(id=>{
          const c=document.querySelector(id)
          if(!c||c.clientWidth<200||c.clientHeight<40)return false
          const preview=document.createElement('canvas')
          const ctx=preview.getContext('2d')
          ctx.drawImage(c,0,0,preview.width,preview.height)
          return new Set(new Uint32Array(ctx.getImageData(0,0,preview.width,preview.height).data.buffer)).size>10
        },id)
      }
    }
    await p.goto(url)
    await p.setInputFiles('#reference','examples/reference.csv')
    await p.click('#openMiluv')
    await board()
    assert.equal(await p.getAttribute('#miluvDetail','aria-pressed'),'true')
    assert.equal(await playhead(),240)
    await values('position',1)
    await p.click('#miluvXY')
    assert.equal(await p.getAttribute('#miluvXY','aria-pressed'),'true')
    await p.click('#miluvTrails')
    assert.equal(await p.getAttribute('#miluvTrails','aria-pressed'),'false')
    await p.click('#miluvReset')
    assert.equal(await p.getAttribute('#miluv3D','aria-pressed'),'true')
    for(const [metric,key] of [['position','Home'],['separation','End']]){
      await p.click('[data-mi-metric="'+metric+'"]')
      assert.ok((await p.innerText('#miluvWins')).includes(String(record.comparison[metric].improved_ticks)))
      await seek.press(key)
      assert.equal(await playhead(),key==='Home'?0:279)
      for(const id of [0,1,2]){await choose(id);await values(metric,id)}
    }
    await seek.press('ArrowLeft')
    assert.equal(await playhead(),278)
    await values('separation',2)
    const gains=Array.from({length:280},(_,i)=>
      errorAt(estimates[0],i,'separation',2)-errorAt(estimates[1],i,'separation',2))
    for(const [button,extreme] of [['#miluvBest',Math.max],['#miluvWorst',Math.min]]){
      await p.click(button)
      assert.equal(await playhead(),gains.indexOf(extreme(...gains)))
      await values('separation',2)
    }
    await seek.press('Home')
    await p.click('#miluvChart')
    assert.ok((await playhead())>30&&(await playhead())<250)
    await values('separation',2)
    const from=await playhead()
    await p.click('#miluvPlay')
    await p.waitForFunction(i=>+document.querySelector('#miluvSeek').value>i,from)
    await p.click('#miluvPlay')
    await values('separation',2)
    const [file]=await Promise.all([p.waitForEvent('download'),p.click('#miluvDownload')])
    const project=JSON.parse(fs.readFileSync(await file.path(),'utf8'))
    assert.equal(project.schema,'moonevo.project/1')
    assert.equal(project.runs.length,2)
    for(const [index,run] of project.runs.entries()){
      assert.equal(run.request.reference,sample.reference)
      assert.equal(run.request.estimate,sample.runs[index].request.estimate)
      assert.match(run.note,/CC BY 4\.0/)
    }
    await p.click('#miluvClose')
    await p.waitForSelector('#miluvLab',{state:'hidden'})
    assert.equal(await p.locator('#reference').evaluate(e=>e.files[0].name),'reference.csv')
    await p.click('#tryCase')
    await p.click('[data-case=miluv]')
    await board()
    await p.keyboard.press('Escape')
    await p.waitForSelector('#miluvLab',{state:'hidden'})
    await p.click('#resetFiles')
    await p.click('#openMiluv')
    await p.click('[data-mi-metric=separation]')
    await choose(0)
    await p.click('#miluvWorst')
    await inspect(0,'distance_abs:ifo001|ifo002')

    // Reload with a fragment so this covers initial dispatch, not just hashchange.
    await p.goto('about:blank')
    await p.setViewportSize({width:390,height:844})
    await p.goto(url+'#miluv')
    await board()
    assert.equal(await p.getAttribute('#miluvDetail','aria-pressed'),'false')
    assert.ok(await p.locator('#miluvPlay').evaluate(e=>e.getBoundingClientRect().bottom<innerHeight))
    await p.click('#miluvDetail')
    assert.equal(await p.getAttribute('#miluvDetail','aria-pressed'),'true')
    await p.click('#miluvDetail')
    await values('position',1)
    await choose(2)
    await seek.press('ArrowRight')
    assert.equal(await playhead(),241)
    await values('position',2)
    await inspect(1,'raw:ifo003')
    assert.deepEqual(errors,[])
    console.log('MILUV Pages verified offline: all entry points, six series, playback, export and workbench')
  }finally{await browser.close()}
}
main(process.argv[2]).catch(e=>{console.error(e);process.exitCode=1})
