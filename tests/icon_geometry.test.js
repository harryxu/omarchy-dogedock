const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const test = require("node:test")
const vm = require("node:vm")

function loadGeometry() {
  const source = fs.readFileSync(path.join(__dirname, "..", "IconGeometry.js"), "utf8")
    .replace(/^\.pragma\s+library\s*\n/, "")
  const context = vm.createContext({})
  vm.runInContext(source, context)
  return context
}

test("IconGeometry ignores faint alpha pixels and centers scaled placement", () => {
  const Geometry = loadGeometry()
  const pixels = new Uint8Array(4 * 4 * 4)

  assert.equal(Geometry.alphaBounds(pixels, 4, 4), null)

  // Alpha below MIN_ARTWORK_ALPHA (32) is treated as transparent shadow.
  pixels[3] = 31
  assert.equal(Geometry.alphaBounds(pixels, 4, 4), null)

  pixels[(1 * 4 + 1) * 4 + 3] = 32
  pixels[(2 * 4 + 1) * 4 + 3] = 255
  const bounds = Geometry.alphaBounds(pixels, 4, 4)
  assert.deepEqual({ ...bounds }, { x: 1, y: 1, width: 1, height: 2 })

  assert.equal(Geometry.placement(null, 4, 20), null)
  const placement = Geometry.placement(bounds, 4, 20)
  assert.deepEqual({ ...placement }, { size: 40, x: -5, y: -10 })
})
