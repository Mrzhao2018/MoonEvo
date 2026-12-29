// Only the explicit hand-off to the workspace may replace a user's analysis.
// Preview both stored trajectories in isolated MoonBit workers.
const miluvIds=['ifo001','ifo002','ifo003']
let cancelMiluvEvaluation
async function miluvEvaluate(project,signal){
  cancelMiluvEvaluation?.()
  const dialog=el('miluvLab'),job=inspectorJob(dialog)
  let rejectPending
  function cancelPreview(){
    job.cancel()
    rejectPending?.(new DOMException('已取消 MILUV 复算','AbortError'))
  }
  function closed(){if(!dialog.open)cancelPreview()}
  checkProject(project.schema===projectSchema&&project.runs.length===2,'MILUV 案例需要两组实验。')
  const runs=project.runs.map(readRun)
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
      checkProject(ids.join()===miluvIds.join()&&summary.complete===280&&time.length===280&&
        time.every((t,j)=>t===String(16000000000+j*100000000)),
        'MILUV 三机实验应从 16 秒起每 100 ms 有一帧，共 280 帧。')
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
  checkProject(member&&Number.isInteger(index)&&index>=0&&index<280,'MILUV 帧或成员无效。')
  const metric=peerIndex===undefined?'raw:'+member:'distance_abs:'+member+'|'+miluvIds[peerIndex]
  const view={...run.view,index,member,metric,panel:'formation'}
  restoreRun(readRun({...run,view}))
}
