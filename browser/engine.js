// Time values travel as strings. Only the MoonBit parser converts them to Int64.
async function evaluateLocal(bytes, request) {
  const {instance} = await WebAssembly.instantiate(bytes)
  const api = instance.exports
  api.reset()
  for (const cp of JSON.stringify(request)) api.append(cp.codePointAt(0))
  const length = api.compute()
  const block = new Uint16Array(8192)
  const parts = []
  for (let i = 0; i < length; i += block.length) {
    const n = Math.min(block.length, length - i)
    for (let j = 0; j < n; j++) block[j] = api.unit_at(i + j)
    parts.push(String.fromCharCode(...block.subarray(0, n)))
  }
  return JSON.parse(parts.join(''))
}

if (typeof module !== 'undefined') module.exports = evaluateLocal
