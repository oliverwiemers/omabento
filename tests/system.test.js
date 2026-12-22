const test = require("node:test")
const assert = require("node:assert/strict")
const load = require("./load.js")

const Cleanup = load("tools/cleanup/Model.js")
const Uninstall = load("tools/uninstall/Model.js")
const Devices = load("tools/devices/Model.js")
const Audio = load("tools/audio/Model.js")
const Config = load("core/Config.js")

test("what could go", () => {
  const cache = Cleanup.parse('{"id": "cache:a:b", "size": 5, "by": "zen"}')
  assert.deepEqual([cache.kind, cache.name, cache.by], ["cache", "a:b", "zen"])
  assert.deepEqual(Cleanup.parse('{"done": true}'), { done: true })
  for (const line of ["", "x", '{"id": "home"}', "null", '{"id": 3}']) assert.equal(Cleanup.parse(line), null)
  const trash = Cleanup.parse('{"id": "trash", "size": 7, "count": 2}')
  assert.deepEqual(Cleanup.sorted([cache, trash]), [trash, cache])
  assert.equal(Cleanup.total([cache, trash]), 7)
  assert.equal(Cleanup.parseResult("").result, "failed")
  assert.equal(Cleanup.parseResult('{"result": "ok", "freed": 3}').freed, 3)
})

test("programs, and the plan to remove one", () => {
  const rows = Uninstall.parse(JSON.stringify({ programs: [
    { package: "zlib-tool", name: "zlib-tool" }, { package: "b", name: "beta", app: true }, { package: "a", name: "Alpha", app: true, guard: "omarchy" }, 7] }))
  assert.deepEqual(rows.map(row => [row.name, Uninstall.locked(row)]), [["Alpha", true], ["beta", false], ["zlib-tool", false]])
  assert.equal(Uninstall.parse("no"), null)

  const plan = Uninstall.parsePlan('{"package": "b", "packages": [{"name": "b", "size": 10}], "running": [], "leftovers": ['
    + '{"path": "/h/.config/b", "kind": "settings", "size": 1}, {"path": "/h/.b", "kind": "data", "size": 5}]}')
  const chosen = Uninstall.ticked(plan)
  assert.deepEqual(chosen, ["/h/.config/b"])
  assert.equal(Uninstall.total(plan, chosen), 11)
  assert.equal(Uninstall.total(plan, Uninstall.flipped(chosen, "/h/.b")), 16)
  assert.deepEqual(Uninstall.flipped(chosen, "/h/.config/b"), [])
  assert.deepEqual(Uninstall.parsePlan('{"error": "needed", "by": "x"}'), { error: "needed", by: "x" })
  assert.equal(Uninstall.parsePlan("").error, "failed")
  assert.equal(Uninstall.parseResult("").result, "failed")
})

const device = (path, percent, state = "Discharging", kind = "Mouse", powerSupply = false) => ({ path, name: path, percent, state, kind, powerSupply })

test("accessories, the emptiest first", () => {
  const rows = Devices.rows([device("mouse", 80.4), device("plug", 0, "Unknown", "LinePower"), device("laptop", 50, "Charging", "Battery", true),
    device("silent", 0, "Unknown"), device("pad", 12, "Charging", "GamingInput")])
  assert.deepEqual(rows.map(row => [row.name, row.percent, row.charging]), [["pad", 12, true], ["mouse", 80, false]])
})

test("one warning per charge", () => {
  const at = (percent, state) => Devices.rows([device("mouse", percent, state)])
  let { warned, alerts } = Devices.check({}, at(21), 20)
  assert.equal(alerts.length, 0)
  const step = (percent, state, limit = 20) => {
    const result = Devices.check(warned, percent === null ? [] : at(percent, state), limit)
    warned = result.warned
    return result.alerts.length
  }
  assert.deepEqual([step(20), step(19), step(22), step(18), step(null), step(17)], [1, 0, 0, 0, 0, 0])
  // Charged for a while, then low again
  assert.deepEqual([step(30, "Charging"), step(20)], [0, 1])
  // Clearly above the limit without having been seen charging
  assert.deepEqual([step(26), step(19)], [0, 1])
  assert.deepEqual([step(5, "Discharging", 0)], [0])
  assert.equal(Devices.batteryGlyph(0, false).length, 2)
  assert.equal(Devices.batteryGlyph(100, false).length, 2)
})

test("the favourite that is connected", () => {
  const here = [{ id: 5, name: "hdmi", label: "TV", glyph: "x" }, { id: 7, name: "usb", label: "DAC", glyph: "y" }]
  const order = [{ name: "bt", label: "Headphones" }, { name: "usb", label: "Old name" }]
  const rows = Audio.rows(order, here)
  assert.deepEqual(rows.map(row => [row.label, row.present]), [["Headphones", false], ["DAC", true], ["TV", true]])
  assert.equal(Audio.preferred(order, here).name, "usb")
  assert.equal(Audio.preferred(order, []), null)
  assert.deepEqual(Audio.moved(rows, "hdmi", -1).map(row => row.name), ["bt", "hdmi", "usb"])
  assert.equal(Audio.moved(rows, "bt", -1), null)
  assert.equal(Audio.moved(rows, "nothing", 1), null)
  assert.deepEqual(Audio.without(rows, "bt"), [{ name: "usb", label: "DAC" }, { name: "hdmi", label: "TV" }])
  assert.equal(Audio.signature(here), Audio.signature(here.slice().reverse()))
  assert.deepEqual(Audio.parseAvailability("a\t1\nb\t0\n\nc"), { a: true, b: false })
  assert.equal(Audio.label("", "Built-in Audio  Analog Stereo", "x"), "Analog Stereo")
  assert.equal(Audio.label("", "", "x"), "x")
})

test("settings of the new tools", () => {
  assert.equal(Config.devicesLimit({}), 20)
  assert.equal(Config.devicesLimit({ devices: { warnAt: 300 } }), 50)
  assert.deepEqual(Config.audioOrder({ audio: { outputs: [{ name: "a" }, { name: "a" }, 3, { label: "x" }] } }, "outputs"), [{ name: "a", label: "" }])
  assert.deepEqual(Config.audioOrder({ audio: { outputs: "a" } }, "outputs"), [])
  assert.deepEqual([Config.shelfKeep({}), Config.downloadsNotify({}), Config.audioAuto({}), Config.devicesSleepOff({})], [false, false, false, false])
})
