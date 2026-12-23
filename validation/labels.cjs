// Run with Node against the generated standalone page, no browser dependencies.
const fs = require('node:fs')
const assert = require('node:assert/strict')
const vm = require('node:vm')
const html = fs.readFileSync(process.argv[2], 'utf8')
const fn = html.slice(html.indexOf('function placeLabels('), html.indexOf('function scene('))
const layout = vm.runInNewContext(fn + '\nplaceLabels')
for (const [x, y] of [[700,420],[45,45],[1330,770]]) {
  const markers = Array.from({length:10}, (_, i) => ({id:i, p:[x,y,i]}))
  const tags = layout(markers)
  assert.equal(new Set(tags.map(m=>m.id)).size,10)
  for (const [i,m] of tags.entries()) {
    assert.deepEqual(m.p,[x,y,i])
    for (const other of tags.slice(0,i)) {
      assert.ok(Math.hypot(m.tag[0]-other.tag[0],m.tag[1]-other.tag[1])>=62)
    }
  }
}
console.log('Label separation passed for three overlapping formations')
