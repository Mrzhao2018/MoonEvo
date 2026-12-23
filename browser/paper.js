// Render only the headings, plain text and pipe tables emitted by MoonEvo.
// User data is inserted as text, never as HTML.
function paperPreview(){
  const body=el('paperBody')
  body.replaceChildren()
  let table=null
  const decode=s=>s.replace(/&#(\d{1,6});/g,(_,n)=>String.fromCodePoint(Number(n)))
  for(const raw of el('paperText').textContent.split('\n')){
    const line=raw.trim()
    if(!line)continue
    if(line.startsWith('|')&&line.endsWith('|')){
      if(/^[|:\s-]+$/.test(line))continue
      const header=!table
      if(header){
        const wrap=part(body,'div','')
        wrap.className='paperTable'
        table=part(wrap,'table','')
      }
      const row=table.insertRow()
      for(const cell of line.slice(1,-1).split('|'))part(row,header?'th':'td',decode(cell.trim()))
    }else{
      table=null
      if(line.startsWith('# '))continue
      part(body,line.startsWith('## ')?'h2':line.startsWith('> ')?'blockquote':'p',decode(line.replace(/^(##|>) /,'')))
    }
  }
  el('paperText').hidden=true
  body.hidden=false
  set('showSource','查看 Markdown')
  const compare=el('paperSource').value==='race'
  el('figureType').hidden=!compare
  el('figureType').value='series'
  paperFigure()
}
function paperFigure(){
  const type=el('figureType').value
  const svg=el('paperSource').value==='race'?raceSVG(race.m,race.unit,raceMetric.value,type):data.overview
  el('figure').src='data:image/svg+xml;charset=utf-8,'+encodeURIComponent(svg)
}
el('figureType').onchange=paperFigure
el('showSource').onclick=()=>{
  const source=el('paperText')
  source.hidden=!source.hidden
  el('paperBody').hidden=!source.hidden
  set('showSource',source.hidden?'查看 Markdown':'查看排版')
}
