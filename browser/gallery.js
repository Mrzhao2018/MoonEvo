const gallery=el('gallery')
const icons=[
 'M3 3h7v7H3z M14 3h7v7h-7z M3 14h7v7H3z M14 14h7v7h-7z',
 'M4 17C-1 4 26 20 20 6 M6 19a2 2 0 1 1-4 0 2 2 0 1 1 4 0 M22 5a2 2 0 1 1-4 0 2 2 0 1 1 4 0',
 'M12 3 3 19l9-4 9 4z M12 3v12 M3 19l9 3 9-3',
 'M3 20h18 M5 16V9 M12 16V3 M19 16V6',
 'M5 2h10l4 4v16H5z M14 2v6h5 M9 12h6 M9 16h6'
]
for(const [i,b] of Array.from(el('tabs').children).slice(0,5).entries()){
  b.insertAdjacentHTML('afterbegin','<svg aria-hidden="true" viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round" stroke-linecap="round"><path d="'+icons[i]+'"/></svg>')
}
el('examples').onclick=()=>{stop();raceStop();gallery.showModal()}
const galleryItems=[
 ['corridor','编队 · 10 机','谁没跟上队形收拢？','从 4.60 秒的偏差峰值追踪 9 号机，沿导览查看机间矩阵。','M2 6H38L78 23H155 M2 54H38L78 37H155','M2 54H59Q82 54 96 37H155'],
 ['slam','定位 · 单机','配准后还剩多少漂移？','对照原始与校正轨迹，定位回环附近仍然存在的局部偏差。','M26 30C26 0 126 0 126 30S26 60 26 30Z','M26 30C26 0 126 0 126 30S70 69 56 43Q26 43 26 30Z'],
 ['loop','算法 · 双轨迹','漏掉难段会改变排名吗？','两条轨迹、45 帧缺测。框选误差曲线，比较同一段路上的表现。','M2 50C52 50 56 5 82 5S112 50 155 50','M2 38C28 38 46 18 56 18 M101 17Q133 42 155 32'],
 ['timing','控制 · 时移','采样时差还是动作滞后？','对照变道动作和时间戳，区分毫秒级采样差与运动延迟。','M2 52H44Q55 52 64 30T84 8H155','M2 52H67Q78 52 87 30T107 8H155'],
 ['direction','双机 · 相对位姿','间距不变，方向也对吗？','两机保持等距，切换观察方向检查相对位置与旋转。','M42 48H89 M89 44v8 M42 44v8','M42 48V4 M38 4h8 M46 4A44 44 0 0 1 89 48'],
 ['tetra','编队 · 几何退化','误差为零，队形还在吗？','检查队形压平时的体积和秩，了解留出残差的适用边界。','M26 41 74 5 132 38 90 55 26 41 132 38 M74 5 90 55','M26 41 74 33 132 38 90 55Z']
]
if(publicTracks)galleryItems.push(
  ['pair','双机 · 共享配准','为什么单机误差几乎为零？','逐机配准掩盖了 20 cm 间距偏差。切换共享配准后查看两机位置。','M12 17H145 M12 43H145','M12 7H145 M12 53H145'])
if(publicTracks)galleryItems.splice(1,0,
 ['kitti','KITTI 00 · 4,541 帧','哪段路最能拉开差距？','同步回放 ORB 和 S-PTAM，比较六段里程上的定位误差。','M6 36 32 48 81 49 91 19 139 28 149 12 72 5 58 32 6 36','M6 36 28 54 85 56 95 18 140 25 149 12 72 5'],
 ['v102','EuRoC · V1_02','飞行轨迹如何对齐？','在真实时间轴上核对 794 个配对，查看平移和姿态误差。','M7 29Q39 -12 77 29T148 29Q120 -12 77 29T7 29','M7 29Q42 0 79 32T148 29'])
for(const [key,category,title,detail,a,b] of galleryItems){
  const btn=part(el('galleryList'),'button','')
  btn.dataset.case=key
  const visual=part(btn,'div','')
  visual.innerHTML='<svg viewBox="0 0 158 60" aria-hidden="true" fill="none" stroke-width="2.2" stroke-linejoin="round"><path stroke="#52ead4" d="'+a+'"/><path stroke="#ffb779" stroke-dasharray="4 3" d="'+b+'"/></svg>'
  part(btn,'small',category)
  part(btn,'strong',title)
  part(btn,'span',detail)
  btn.onclick=()=>{
    gallery.close()
    if(key==='loop'||key==='kitti'){
      // Keep the old dataset and playhead if a case is cancelled.
      stageImport('正在对比算法',()=>({...raceInputs(key),alignment:'se3',eval_ns:[]}),result=>{
        raceFit.value='se3';raceExample.value=key
        openComparison({result})
      },message=>{
        if(!message)return
        if(!el('startPage').hidden)set('intakeError',message)
        else if(workspace==='race')set('raceState',message)
        else status(message,true)
      })
    }else run(key)
  }
}
