function comparisonReport(holder){
  const {r,m,unit,segments}=race
  const title=el('raceTitle').textContent
  const key=raceMetric.value
  const mode=raceFit.selectedOptions[0].text
  const label=s=>s.replace(/[|<>\r\n\[\]_*\x60\\]/g,' ')
  const rows=[
    '# '+title,'',
    'MoonEvo '+r.version+' · '+mode+' · '+r.times_ns.length+' 参考帧 · '+r.fit_times_ns.length+' 共同拟合帧',
    '',el('raceState').textContent,'',
    '每项指标单独取共同有效样本。RPE 步长为 '+r.step+' 个参考帧间隔。','',
    '| 指标 | 算法 | 单位 | 有效 / 总数 | 自身 RMSE | 共同样本 | 共同 RMSE | 共同 P95 |',
    '|---|---|---|---:|---:|---:|---:|---:|'
  ]
  const csv=['algorithm_index,label,metric,unit,total,valid,available_rmse,common_count,common_rmse,common_p95']
  for(const [id,metric] of Object.entries(r.metrics)){
    metric.runs.forEach(({label:name,available:a,common:c},i)=>{
      rows.push('| '+[raceNames[id],label(name),metric.unit,a.valid+' / '+a.total,fmt(a.rmse,6),c.valid,fmt(c.rmse,6),fmt(c.p95,6)].join(' | ')+' |')
      const safe=/^[=+@-]/.test(name.trim())?"'"+name:name
      csv.push([i,'"'+safe.replaceAll('"','""')+'"',id,metric.unit,a.total,a.valid,a.rmse,c.valid,c.rmse,c.p95].join(','))
    })
  }
  rows.push('','## '+raceNames[key]+' · 分段 RMSE（'+unit+'）','',
    '| 参考范围 | 共同样本 | '+r.labels.map(label).join(' | ')+' |',
    '|---|---:|'+'---:|'.repeat(r.labels.length))
  for(const s of segments){
    rows.push('| '+fmt(s.start,2)+'–'+fmt(s.end,2)+' '+s.unit+' | '+s.count+' | '+s.rmse.map(v=>fmt(v,6)).join(' | ')+' |')
  }
  set('reportTitle',title+' · 算法对比')
  set('paperText',rows.join('\n'))
  part(holder,'button','↓ 报告 Markdown').onclick=()=>download('algorithms.md',rows.join('\n'))
  part(holder,'button','↓ 指标 CSV').onclick=()=>download('scores.csv',csv.join('\n'))
  part(holder,'button','↓ 逐帧 JSON').onclick=()=>el('raceSave').click()
  for(const [name,type] of [['CDF','cdf'],['箱线图','box']]){
    const b=part(holder,'button','↓ '+name+' SVG')
    b.disabled=!m.common_indices.length
    b.onclick=()=>download(type+'.svg',raceSVG(m,unit,key,type))
  }
  part(holder,'button','↓ 误差曲线 SVG').onclick=()=>download('errors.svg',raceSVG(m,unit,key))
}
function raceSVG(m,unit,key,type='series'){
  const esc=s=>s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;')
  const {times,max}=race
  const svg=['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1080 510" width="1080" height="510" font-family="sans-serif" font-size="15" fill="#19283a">',
    '<rect width="1080" height="510" fill="white"/>',
    '<text x="80" y="35" font-size="20">'+raceNames[key]+' ('+unit+') · '+race.r.alignment+' · MoonEvo</text>']
  const colors=['#00786c','#7251b3','#be4058','#2267b5']
  const dash=['','10 4','3 4','12 4 2 4']
  if(type!=='series'){
    const box=type==='box',cap=Math.max(0,...race.sorted.map(a=>a.at(-1)||0))||1
    const x=v=>90+900*(v/cap),y=f=>430-f*310
    svg.push('<text x="1000" y="35" text-anchor="end">'+(box?'Min / Q1 / Median / Q3 / Max':'Empirical CDF')+' · n = '+m.common_indices.length+'</text>')
    if(!m.common_indices.length)return svg.join('')+'<text x="100" y="200">无共同样本</text></svg>'
    for(let i=0;i<=5;i++){
      const u=x(cap*i/5),v=y(i/5)
      svg.push('<path stroke="#dae3ef" d="M'+u+' 115V430"/><text text-anchor="middle" x="'+u+'" y="460">'+(cap*i/5).toPrecision(4)+'</text>')
      if(!box)svg.push('<path stroke="#dae3ef" d="M90 '+v+'h900"/><text text-anchor="end" x="76" y="'+(v+5)+'">'+(i*20)+'%</text>')
    }
    race.sorted.forEach((a,j)=>{
      const color=colors[j],name=esc(m.runs[j].label.slice(0,36))
      if(box){
        const [lo,q1,med,q3,hi]=race.quartiles[j].map(x),v=y(1-(j+.5)/race.sorted.length)
        svg.push('<text x="90" y="'+(v-22)+'" fill="'+color+'">'+name+' · '+race.quartiles[j][2].toPrecision(5)+' '+unit+'</text>',
          '<g stroke="'+color+'" stroke-width="2"><path d="M'+lo+' '+v+'H'+hi+' M'+lo+' '+(v-9)+'v18 M'+hi+' '+(v-9)+'v18"/>',
          '<rect x="'+q1+'" y="'+(v-14)+'" width="'+(q3-q1)+'" height="28" fill="white"/><path d="M'+med+' '+(v-14)+'v28" stroke-width="4"/></g>')
      }else{
        const u=90+470*(j%2),v=69+24*Math.floor(j/2)
        const d='M90 430'+a.map((v,k)=>'H'+fmt(x(v),3)+'V'+fmt(y((k+1)/a.length),3)).join('')+'H990'
        svg.push('<text x="'+(u+44)+'" y="'+v+'">'+name+'</text><path d="M'+u+' '+(v-5)+'h38 '+d+'" stroke="'+color+'" stroke-width="2" stroke-dasharray="'+(dash[j]||'none')+'" fill="none"/>')
      }
    })
    return svg.join('')+'<text x="540" y="493" text-anchor="middle">Error ('+unit+')</text></svg>'
  }
  const top=max||1,end=times.at(-1)||1
  for(let i=0;i<=5;i++){
    const y=434-62*i
    svg.push('<path stroke="#dce3ef" d="M80 '+y+'h940"/>',
      '<text x="69" text-anchor="end" y="'+(y+5)+'">'+(i*top/5).toPrecision(3)+'</text>',
      '<text x="'+(80+188*i)+'" text-anchor="middle" y="463">'+fmt(race.offset+end*i/5,2)+'</text>')
  }
  svg.push('<text x="550" y="494" text-anchor="middle">Time from start (s)</text>')
  m.runs.forEach((s,j)=>{
    const color=colors[j]
    const u=80+480*(j%2),v=72+26*Math.floor(j/2)
    svg.push('<path d="M'+u+' '+(v-5)+'h38" stroke="'+color+'" stroke-width="2" stroke-dasharray="'+(dash[j]||'none')+'"/><text x="'+(u+44)+'" y="'+v+'">'+esc(s.label.slice(0,36))+'</text>')
    let pen=false,path=''
    s.values.forEach((v,i)=>{
      if(v==null){pen=false;return}
      path+=(pen?'L':'M')+fmt(80+940*(times[i]/end),3)+' '+fmt(434-310*(v/top),3)
      if(!pen&&s.values[i+1]==null)path+='l0 0'
      pen=true
    })
    svg.push('<path fill="none" stroke="'+color+'" stroke-width="2" stroke-linecap="round" stroke-dasharray="'+(dash[j]||'none')+'" d="'+path+'"/>')
  })
  return svg.join('\n')+'</svg>'
}
