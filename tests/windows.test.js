const test = require("node:test")
const assert = require("node:assert/strict")
const load = require("./load.js")

const Radial = load("tools/radial/Model.js")
const Switcher = load("tools/switcher/Model.js")
const Windows = load("core/Windows.js")

const client = (address, focusHistoryID, workspace, more) => ({ address, focusHistoryID, workspace, "class": "foot", title: "t", size: [1600, 900], mapped: true, hidden: false, ...more })
const list = Windows.parse(JSON.stringify([
  client("0xc", -1, { id: 3, name: "3" }), client("0xb", 1, { id: 2, name: "mail" }), client("0xa", 0, { id: 1, name: "1" }),
  client("0xd", 2, { id: -98, name: "special:minimized" }, { "class": "signal" }), client("0xe", 3, { id: -97, name: "special:scratch" }),
  client("0xf", 4, { id: 1, name: "1" }, { hidden: true }), client("0x9", 5, { id: 1, name: "1" }, { mapped: false }),
  client('0x1" })', 6, { id: 1, name: "1" }), null
]))
const keys = entries => entries.map(entry => entry.key)

test("windows, the one used last first", () => {
  assert.deepEqual(keys(list), ["0xa", "0xb", "0xd", "0xe", "0xc"])
  assert.equal(list[1].place, "mail")
  assert.equal(list[2].minimized, true)
  assert.equal(list[2].place, "")
  assert.deepEqual(Windows.parse("nope"), [])
  assert.deepEqual(Windows.appIds(list, ["steam", "foot"]), ["foot", "signal", "steam"])
})

test("going to a window", () => {
  assert.equal(Windows.activate(list[1]),
    'hl.dispatch(hl.dsp.focus({ window = "address:0xb" })) hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = "address:0xb" }))')
  assert.match(Windows.activate(list[2]), /get_active_workspace.*window\.move.*focus/)
  assert.match(Windows.close(list[0]), /window\.close\(\{ window = "address:0xa" \}\)/)
})

test("which windows the switcher shows", () => {
  assert.deepEqual(keys(Switcher.shown(list, false)), ["0xa", "0xb", "0xd", "0xc"])
  assert.deepEqual(keys(Switcher.shown(list, true)), ["0xa"])
  assert.deepEqual(Switcher.shown([], true), [])
  assert.equal(Switcher.step(0, 4, -1), 3)
  assert.equal(Switcher.step(3, 4, 1), 0)
  assert.equal(Switcher.step(0, 0, 1), 0)
})

test("cards fit the screen, however many there are", () => {
  for (const count of [1, 5, 12, 40, 90]) {
    const windows = Array.from({ length: count }, (_, index) => ({ width: index % 3 ? 1600 : 500, height: 900 }))
    const plan = Switcher.layout(windows, 1600, 850, 12, 190, 34)
    assert.deepEqual(plan.rows.flat(), windows.map((_, index) => index))
    for (const row of plan.rows) assert.ok(row.reduce((sum, index) => sum + plan.widths[index], 12 * (row.length - 1)) <= 1600)
    assert.ok(plan.rows.length * (plan.height + 34) + (plan.rows.length - 1) * 12 <= 850, `${count}`)
  }
})

test("up and down go to the card closest", () => {
  const windows = Array.from({ length: 7 }, () => ({ width: 1600, height: 900 }))
  const plan = Switcher.layout(windows, 1300, 850, 12, 190, 34)
  assert.deepEqual(plan.rows, [[0, 1, 2], [3, 4, 5], [6]])
  assert.equal(Switcher.vertical(plan, 1, 1, 12), 4)
  assert.equal(Switcher.vertical(plan, 3, 1, 12), 6)
  assert.equal(Switcher.vertical(plan, 6, -1, 12), 4)
  assert.equal(Switcher.vertical(plan, 1, -1, 12), 1)
})

test("the ring: places clockwise from the top, picked by direction", () => {
  const round = place => [Math.round(place.x), Math.round(place.y)]
  assert.deepEqual(round(Radial.place(0, 4, 100)), [0, -100])
  assert.deepEqual(round(Radial.place(1, 4, 100)), [100, 0])
  for (let count = 1; count <= Radial.MOST; count++)
    for (let index = 0; index < count; index++) {
      const at = Radial.place(index, count, 300)
      assert.equal(Radial.pick(at.x, at.y, count, 34), index, `${index} of ${count}`)
    }
  assert.equal(Radial.pick(10, 10, 8, 34), -1)
  assert.equal(Radial.pick(100, 100, 0, 34), -1)
  assert.equal(Radial.middle(5, 1000, 150), 150)
  assert.equal(Radial.middle(995, 1000, 150), 850)
  assert.equal(Radial.middle(20, 200, 150), 100)
})

test("changing the ring", () => {
  assert.deepEqual(Radial.moved(["a", "b", "c"], 2, -1), ["a", "c", "b"])
  assert.equal(Radial.moved(["a"], 0, 1), null)
  assert.deepEqual(Radial.without(["a", "b"], 0), ["b"])
  assert.deepEqual(Radial.withItem(["a"], "a"), ["a"])
  assert.equal(Radial.withItem([..."abcdefgh"], "i").length, 8)
})
