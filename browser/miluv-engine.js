// Only the explicit hand-off to the workspace may replace a user's analysis.
// Preview both stored trajectories in isolated MoonBit workers.
const miluvIds=['ifo001','ifo002','ifo003']
const miluvRunLengths=new WeakMap()
let cancelMiluvEvaluation
async function miluvEvaluate(project,signal,expectedTimes=null){
  cancelMiluvEvaluation?.()
  // Work in integer deciseconds before converting to the worker's ns strings.
  // Missing timestamps must stay missing, even on a flight with a long dropout.
  const times=expectedTimes??Array.from({length:280},(_,i)=>(160+i)/10)
  checkProject(Array.isArray(times)&&times.length>0&&times.every((t,i)=>
    Number.isSafeInteger(t*10)&&t>=0&&(!i||times[i-1]<t)),'MILUV 评分时刻无效。')
  const axis=times.map(t=>String(t*10*100000000))
  const dialog=el('miluvLab'),job=inspectorJob(dialog)
  let rejectPending
  function cancelPreview(){
    job.cancel()
    rejectPending?.(new DOMException('已取消 MILUV 复算','AbortError'))
  }
  function closed(){if(!dialog.open)cancelPreview()}
  checkProject(project?.schema===projectSchema&&Array.isArray(project.runs)&&project.runs.length===2,
    'MILUV 案例需要两组实验。')
  const runs=project.runs.map(readRun)
  checkProject(runs.every((r,i)=>r.type==='fleet'&&r.names.estimate===['anchors.csv','cooperative.csv'][i]&&
    r.request.alignment==='none'&&r.request.offset_ns==='0'&&r.request.tolerance_ns==='0'),
    'MILUV 案例需要独立和协同两组原始坐标系实验。')
  checkProject(runs[0].request.reference===runs[1].request.reference,'两次实验的动捕参考不同。')
  const result={times:[],truth:[],tracks:[],position:[],separation:[]}
  const pairs=['ifo001|ifo002','ifo001|ifo003','ifo002|ifo003']
  cancelMiluvEvaluation=cancelPreview
  dialog.addEventListener('close',closed)
  signal?.addEventListener('abort',cancelPreview)
  try{
    for(const [i,run] of runs.entries()){
      const report=await new Promise((resolve,reject)=>{
        rejectPending=reject
        if(!dialog.open||signal?.aborted)return cancelPreview()
        job.run(run.request,resolve,message=>reject(Error(run.name+' · '+message)))
      })
      const {ids,time,summary,tracks,series}=report
      checkProject(summary.config.alignment==='none'&&!Object.keys(summary.alignment.transforms).length,
        'MILUV 案例要求在原始坐标系评估。')
      checkProject(ids.join()===miluvIds.join()&&summary.complete===axis.length&&time.length===axis.length&&
        time.every((t,j)=>t===axis[j]),'MILUV 三机实验与共同评分时间轴不一致。')
      function path(side){
        return time.map((_,j)=>ids.map(id=>{
          const p=tracks[id][j][side]
          checkProject(p?.length===3&&p.every(Number.isFinite),'MILUV 轨迹存在无效位置。')
          return p
        }))
      }
      function errors(metric,keys){
        return time.map((_,j)=>keys.map(key=>{
          const value=series.get(metric+':'+key)?.[j]?.value
          checkProject(Number.isFinite(value)&&value>=0,'MILUV 指标缺失或无效。')
          return value
        }))
      }
      if(i===0){
        result.times=time.map(t=>Number(t)/1e9)
        result.truth=path(0)
      }
      result.tracks.push(path(1))
      result.position.push(errors('raw',ids))
      result.separation.push(errors('distance_abs',pairs))
    }
    for(const run of project.runs)miluvRunLengths.set(run,axis.length)
    return result
  }finally{
    job.cancel()
    dialog.removeEventListener('close',closed)
    signal?.removeEventListener('abort',cancelPreview)
    if(cancelMiluvEvaluation===cancelPreview)cancelMiluvEvaluation=null
  }
}

function miluvInspect(run,index,robotIndex,peerIndex){
  const member=miluvIds[robotIndex]
  checkProject(member&&Number.isInteger(index)&&index>=0&&index<miluvRunLengths.get(run)&&
    (peerIndex===undefined||miluvIds[peerIndex]&&peerIndex>robotIndex),'MILUV 帧或成员无效。')
  const metric=peerIndex===undefined?'raw:'+member:'distance_abs:'+member+'|'+miluvIds[peerIndex]
  const view={...run.view,index,member,metric,panel:'formation'}
  restoreRun(readRun({...run,view}))
}

// Compressed and inflated data are bounded independently. In particular, do
// not trust Content-Length or forward the user's draft to a network service.
async function miluvBytes(stream,limit,signal){
  const reader=stream.getReader(),chunks=[]
  let n=0
  try{
    for(;;){
      signal?.throwIfAborted()
      const {done,value}=await reader.read()
      if(done)break
      n+=value.byteLength
      checkProject(n<=limit,'MILUV 数据包超过大小限制。')
      chunks.push(value)
    }
  }finally{
    await reader.cancel().catch(()=>{})
    reader.releaseLock()
  }
  const bytes=new Uint8Array(n)
  let offset=0
  for(const chunk of chunks){bytes.set(chunk,offset);offset+=chunk.byteLength}
  return bytes
}

async function miluvFetch(entry,signal){
  const {file,flight,bytes,sha256}=entry
  checkProject(/^[a-zA-Z0-9_]+$/.test(flight)&&/^[a-f0-9]{64}$/.test(sha256)&&
    file===flight+'.'+sha256.slice(0,12)+'.bin'&&Number.isSafeInteger(bytes)&&bytes>0&&bytes<=4*MiB,
    'MILUV 数据包目录无效。')
  checkProject(location.protocol!=='file:'&&crypto.subtle&&typeof DecompressionStream==='function',
    '多场景回放需要使用新版浏览器，通过 HTTPS 或 localhost 打开 Studio。')
  let compressed
  try{
    const response=await fetch('./miluv/'+file,{signal,mode:'same-origin',credentials:'omit',redirect:'error'})
    checkProject(response.ok&&response.body,'下载 MILUV 数据包失败（HTTP '+response.status+'）。')
    compressed=await miluvBytes(response.body,bytes,signal)
  }catch(e){
    signal?.throwIfAborted()
    if(e instanceof TypeError)throw Error('无法下载本次飞行，请检查网络后重试。')
    throw e
  }
  const hash=new Uint8Array(await crypto.subtle.digest('SHA-256',compressed))
  signal?.throwIfAborted()
  checkProject(compressed.length===bytes&&hash.every((v,i)=>v===parseInt(sha256.slice(i*2,i*2+2),16)),
    'MILUV 数据包校验失败，请刷新页面后重试。')
  try{
    const stream=new Blob([compressed]).stream().pipeThrough(new DecompressionStream('gzip'),{signal})
    const data=await miluvBytes(stream,8*MiB,signal)
    signal?.throwIfAborted()
    return JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(data))
  }catch(e){
    signal?.throwIfAborted()
    throw Error('MILUV 数据包无法解压或读取，请刷新页面后重试。')
  }
}

// Use the stored shared mask solely to request the correct worker time axis.
// MoonBit independently checks the support, thresholds and resulting errors.
async function miluvLoad(entry,signal){
  let project=null,result=null
  const {flight,anchors,rows,project:stored,credit}=entry?await miluvFetch(entry,signal):{
    ...miluvAtlas.quick,project:JSON.parse(el('miluvSample').textContent)
  }
  if(entry)checkProject(flight===entry.flight&&Array.isArray(anchors)&&anchors.length===6&&
    anchors.every(p=>Array.isArray(p)&&p.length===3&&p.every(Number.isFinite))&&
    typeof credit==='string'&&credit.includes('CC BY 4.0'),'MILUV 飞行标识、锚点或数据来源无效。')
  const n=entry?.air_ticks??280,start=entry?.start_s??16
  checkProject(rows.length===n*3&&rows.at(-1)[0]===((entry?.stop_s??44)*10-1)/10&&rows[0][0]===start,
    'MILUV 时间范围无效。')
  const times=rows.filter((r,i)=>i%3===0&&!(r[7]&49)).map(r=>r[0])
  checkProject(times.length===(entry?.valid??280),'MILUV 有效帧数量不一致。')
  if(times.length){
    const {reference,...sample}=stored
    project=sample
    checkProject(typeof reference==='string'&&Array.isArray(sample.runs)&&sample.runs.length===2,
      'MILUV 飞行项目无效。')
    for(const run of project.runs)run.request.reference=reference
    result=await miluvEvaluate(project,signal,entry?times:null)
    result.anchors=anchors
  }else checkProject(stored===null&&entry.position===null&&entry.separation===null,'MILUV 无解场次不应附带评分。')
  signal.throwIfAborted()
  const miluv={rows,position:result?.position??[[],[]],separation:result?.separation??[[],[]]}
  const job=inspectorJob(el('miluvLab'))
  const review=await new Promise((resolve,reject)=>{
    const abort=()=>{job.cancel();reject(signal.reason)}
    signal.addEventListener('abort',abort,{once:true})
    function finish(cb,v){
      signal.removeEventListener('abort',abort)
      cb(v)
    }
    job.run({miluv},data=>finish(resolve,data.review),msg=>finish(reject,Error(msg)))
  })
  if(entry&&result)for(const metric of ['position','separation']){
    checkProject(Number.isFinite(entry[metric])&&Math.abs(review[metric].gain-entry[metric])<1e-5,
      'MILUV 复算结果与飞行目录不一致。')
  }
  return {project,result,rows,anchors,review}
}
