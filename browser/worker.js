const wasm=Uint8Array.from(atob('__WASM__'),c=>c.charCodeAt(0))
self.onmessage=async ({data})=>{
  try{
    if(!WebAssembly.validate(wasm))throw Error('浏览器不支持 WasmGC，请使用较新版 Edge 或 Chrome。')
    const result=await evaluateLocal(wasm,data)
    if(result.error)throw Error(result.error)
    if(result.review||result.comparison||result.race||result.quality||result.scan||result.segment||result.segments){self.postMessage(result);return}
    // Index source rows off the UI thread. Preserve nanoseconds as strings.
    const times=new Map(result.time.map((t,i)=>[t,i]))
    const series=new Map()
    for(const row of result.csv.trimEnd().split('\n').slice(1)){
      const [t,id,key,value,valid,reason,lines]=row.split(',')
      const k=key+':'+id
      if(!series.has(k))series.set(k,new Array(times.size).fill(null))
      series.get(k)[times.get(t)]={value:valid==='1'?Number(value):null,reason,lines}
    }
    result.series=series
    self.postMessage(result)
  }catch(err){self.postMessage({error:err.message})}
}
