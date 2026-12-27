const {chromium}=require('playwright-core')
const assert=require('node:assert/strict')
const {pathToFileURL}=require('node:url')
async function checkQuality(p,key){
  await p.click('#qualityOpen')
  await p.locator('#qualityBody').waitFor()
  const hints=await p.locator('#qHints [data-code]').evaluateAll(cards=>
    cards.map(({dataset:d})=>[d.code,d.scope,d.level]))
  const note=await p.innerText('#qPairNote')
  assert.match(note,/0 段缺口/)
  assert.ok(await p.isHidden('#qJump'))
  if(key==='v102'){
    // V102 has 807 estimates, four duplicates. The last nine unique stamps
    // lie beyond the final reference by more than the 10 ms tolerance.
    assert.deepEqual(hints,[['evo_unmatched','sync','warning'],['partial_overlap','input','info']])
    assert.match(await p.innerText('#qAttention'),/1 台需关注/)
    assert.match(await p.innerText('#qMetrics'),/样本数\s+16702\s+803/)
    assert.match(await p.innerText('[data-code=evo_unmatched]'),/803 个估计查询中有 9 个未匹配。晚于参考终点 9 个/)
    assert.match(await p.innerText('[data-code=partial_overlap]'),/79\.299999587 s/)
    assert.match(note,/查询匹配率 98\.9%/)
    assert.match(note,/参考复用 0 次，估计复用 0 次/)
    assert.match(await p.innerText('#qRate'),/794 \/ 794 帧\s+100\.0%/)
  }else{
    // All three KITTI 00 files have 4541 rows and no measured timestamps.
    assert.deepEqual(hints,[['nominal_time','input','info']])
    assert.match(await p.innerText('#qAttention'),/0 台需关注/)
    assert.match(await p.innerText('#qClock'),/名义 10 Hz/)
    assert.match(await p.innerText('#qHints'),/帧号.*原始时间戳/s)
    assert.match(await p.innerText('#qRate'),/4541 \/ 4541 帧\s+100\.0%/)
  }
  await p.click('#offsetTab')
  assert.ok(await p.isHidden('#offsetRun'))
  assert.match(await p.innerText('#offsetStatus'),key==='v102'?/一对一配对/:/名义时间/)
  await p.click('#quality [data-close]')
}
async function main(){
  const browser=await chromium.launch({channel:'msedge',headless:true})
  try{
    const p=await browser.newPage({offline:true,viewport:{width:1400,height:960}})
    const errors=[]
    p.on('pageerror',e=>{errors.push(e.message);console.error(e.stack)})
    await p.goto(pathToFileURL(process.argv[2]||'out/MoonEvo-Public.html').href+'#corridor')
    await p.locator('#status').filter({hasText:'计算完成'}).waitFor()
    // NumPy SVD fit on the same pairs, enforcing det(R) = +1.
    const expected={
      orb:[[1.303449714565,0],[.937709073611,0]],
      sptam:[[3.738487907583,4534],[3.635293564339,4539]],
      v102:[[.091747331120,34],[.083848326127,34]]
    }
    for(const key of Object.keys(expected)){
      await p.selectOption('#experiment',key)
      for(const mode of ['shared','sim3']){
        if(mode==='sim3')await p.selectOption('#publicFit',mode)
        await p.waitForFunction(()=>/计算完成|失败/.test(el('status').textContent))
        console.log(await p.innerText('#status'))
        assert.match(await p.innerText('#status'),/计算完成/)
        await checkQuality(p,key)
        const [value,index]=expected[key][Number(mode==='sim3')]
        const [name,current,max,n,rmse,split]=await p.evaluate(()=>[
          metric.value,frame,peak,data.time.length,data.summary.metrics[metric.value].rmse,slamView.split])
        assert.deepEqual([name,current,max,n,split],[mode+':A',index,index,key==='v102'?794:4541,true])
        assert.ok(Math.abs(rmse-value)<1e-9)
        if(key==='orb'){
          await p.click('#orbit')
          assert.ok(await p.evaluate(()=>pitch>0))
          await p.click('#reset')
          assert.equal(await p.evaluate(()=>pitch),0)
        }
      }
      if(await p.isVisible('#publicFit')){
        await p.selectOption('#publicFit','shared')
        await p.waitForFunction(()=>/计算完成|失败/.test(el('status').textContent))
      }
      if(key!=='v102'){
        await p.click('[data-panel=compare]')
        await p.click('#pin')
        if(key==='sptam'){
          await p.waitForFunction(()=>comparison||el('compareState').textContent.includes('不兼容'))
          assert.match(await p.innerText('#compareState'),/4541 个共同样本/)
        }
      }
    }
    await p.selectOption('#experiment','slam')
    await p.locator('#status').filter({hasText:'481 帧'}).waitFor()
    assert.equal(await p.isVisible('#publicTools'),false)
    assert.deepEqual(errors,[])
  }finally{await browser.close()}
}
main().catch(e=>{console.error(e);process.exitCode=1})
