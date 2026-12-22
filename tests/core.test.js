const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const load = require("./load.js")

const Registry = load("core/Registry.js")
const Config = load("core/Config.js")
const Grid = load("core/Grid.js")
const Search = load("core/Search.js")
const root = path.join(__dirname, "..")

test("every tool's files exist", () => {
  for (const tool of Registry.TOOLS) {
    assert.ok(fs.existsSync(path.join(root, tool.view)), tool.view)
    if (tool.service) assert.ok(fs.existsSync(path.join(root, tool.service)), tool.service)
  }
})

test("an empty config is the defaults, with every tool on", () => {
  const { config, error } = Config.parse("")
  assert.equal(error, false)
  for (const id of Registry.toolIds()) assert.equal(Config.toolEnabled(config, id), true)
  assert.deepEqual(Config.timerSettings(config), Config.DEFAULTS.timer)
  assert.equal(Config.linksAuto(config), false)
})

test("text that isn't a JSON object is an error, not an empty config", () => {
  for (const text of ["{", "[]", "3", "null", "{\"tools\": }"]) assert.equal(Config.parse(text).error, true, text)
})

test("values out of range or of the wrong type fall back", () => {
  const settings = Config.timerSettings({ timer: { workMinutes: 9999, breakMinutes: "x", longBreakMinutes: null, rounds: 0, sound: "no" } })
  assert.deepEqual(settings, { workMinutes: 180, breakMinutes: 5, longBreakMinutes: 15, rounds: 1, sound: true })
  assert.deepEqual(Config.timerSettings({ timer: [] }), Config.DEFAULTS.timer)
})

test("setting a value keeps everything else, unknown keys too", () => {
  const before = { version: 1, future: { a: 1 }, tools: { notes: false, later: true } }
  const after = Config.withValue(before, "tools", "timer", false)
  assert.deepEqual(after, { version: 1, future: { a: 1 }, tools: { notes: false, later: true, timer: false } })
  assert.equal(before.tools.timer, undefined)
  assert.deepEqual(Config.parse(Config.serialize(after)).config, after)
})

test("the cursor moves within a grid and on into the next", () => {
  // 0 1 2      three columns
  // 3 4
  // 5 6 7 8    four columns
  const sections = [{ count: 5, columns: 3 }, { count: 4, columns: 4 }]
  assert.equal(Grid.move(0, 1, 0, sections), 1)
  assert.equal(Grid.move(0, -1, 0, sections), 0)
  assert.equal(Grid.move(8, 1, 0, sections), 8)
  assert.equal(Grid.move(1, 0, 1, sections), 4)
  assert.equal(Grid.move(2, 0, 1, sections), 4)
  assert.equal(Grid.move(3, 0, 1, sections), 5)
  assert.equal(Grid.move(8, 0, -1, sections), 4)
  assert.equal(Grid.move(5, 0, -1, sections), 3)
  assert.equal(Grid.move(8, 0, 1, sections), 8)
  assert.equal(Grid.move(0, 0, -1, sections), 0)
})

test("a grid without tools still reaches the shortcuts", () => {
  const sections = [{ count: 0, columns: 3 }, { count: 4, columns: 4 }]
  assert.equal(Grid.move(0, 1, 0, sections), 1)
  assert.equal(Grid.move(0, 0, -1, sections), 0)
  assert.equal(Grid.move(0, 1, 0, [{ count: 0, columns: 3 }]), -1)
})

test("search wants every word", () => {
  assert.equal(Search.matches("node 80", "node server.js 8080"), true)
  assert.equal(Search.matches("node 90", "node server.js 8080"), false)
  assert.equal(Search.matches("  ", "anything"), true)
})
