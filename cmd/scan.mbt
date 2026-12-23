///|
fn scan_page(data : Json) -> String {
  let page =
    #|<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
    #|<link rel="icon" href="data:,"><title>MoonEvo · 时间偏移扫描</title><style>__THEME__
    #|main{max-width:930px}article{padding:18px;overflow:auto}table{width:100%;min-width:520px;text-align:right;font:15px var(--mono);border-spacing:10px}th{color:#a2b4ca}td{padding:6px;background-repeat:no-repeat}p{color:#bcd0e6}</style>
    #|<main><header>__BRAND__</div><select aria-label="机器人" id="robot"></select></header>
    #|<article class="card"><h2>时间偏移扫描 · 原始位置误差</h2>
    #|<p id="info"></p><table><thead><tr><th>追加偏移 (ns)</th><th>覆盖率</th><th>RMSE (cm)</th><th>共同帧 RMSE (cm)</th></tr></thead><tbody></tbody></table>
    #|<p>正值将估计时间戳向后移。两列误差使用同一比例，最低值不能单独证明时钟偏差。</p></article></main>
    #|<script>
    #|const data=__DATA__,select=document.querySelector('select'),body=document.querySelector('tbody')
    #|for(const id of Object.keys(data))select.add(new Option(id,id))
    #|function draw(){
    #| const {total,common,rows}=data[select.value]
    #| document.getElementById('info').textContent='共同有效 '+common+' / '+total+' 帧'
    #| const max=rows.reduce((m,r)=>Math.max(m,r.rmse_m,r.common_rmse_m),0)
    #| body.replaceChildren()
    #| for(const r of rows){
    #|  const tr=body.insertRow();tr.insertCell().textContent=r.offset_ns
    #|  for(const [v,scale,unit] of [[r.coverage,1,'%'],[r.rmse_m,max,''],[r.common_rmse_m,max,'']]){
    #|   const td=tr.insertCell();td.textContent=v==null?'—':(100*v).toFixed(2)+unit
    #|   if(scale&&v)td.style.background='linear-gradient(90deg,'+(unit?'#185353':'#294772')+' '+100*v/scale+'%,transparent 0)'
    #|  }
    #| }
    #|}
    #|select.onchange=draw;draw()
    #|</script></html>
  page
  .replace_all(old="__THEME__", new=studio_theme())
  .replace_all(old="__BRAND__", new=studio_brand())
  .replace_all(
    old="__DATA__",
    new=data.stringify().replace_all(old="<", new="\\u003c"),
  )
}
