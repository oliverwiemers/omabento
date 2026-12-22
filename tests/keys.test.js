const test = require("node:test")
const assert = require("node:assert/strict")
const load = require("./load.js")

const Actions = load("core/Actions.js")
const Binds = load("core/Binds.js")
const Config = load("core/Config.js")
const Keys = load("tools/keys/Model.js")
const Lua = load("core/Lua.js")

const SUPER = 0x10000000, CTRL = 0x04000000, ALT = 0x08000000, SHIFT = 0x02000000
const TAB = 0x01000001, BACKTAB = 0x01000002
const triggers = keys => keys.map(entry => entry.trigger)

test("values written as Lua stay what they are", () => {
  assert.equal(Lua.quote('a"b\\c\nd'), '"a\\"b\\\\c\\010d"')
  assert.equal(Lua.quote('"); os.execute("x'), '"\\"); os.execute(\\"x"')
  assert.equal(Lua.write({ a: [1, true, null, "x"], 'b"]=1': false }), '{["a"]={1,true,nil,"x"},["b\\"]=1"]=false}')
  assert.equal(Lua.write(NaN), "0")
  assert.equal(Lua.write(undefined), "nil")
})

test("a key press becomes a trigger", () => {
  const trigger = (...args) => Binds.fromKey(...args, true)
  assert.deepEqual(trigger(0x41, SUPER | ALT, 38), { trigger: "SUPER + ALT + A", label: "Super + Alt + A", code: 38 })
  assert.deepEqual(trigger(TAB, ALT, 23), { trigger: "ALT + TAB", label: "Alt + Tab", code: 23 })
  // Shift makes another key of Tab and another character of a digit.
  assert.equal(trigger(BACKTAB, ALT | SHIFT, 23).trigger, "ALT + SHIFT + TAB")
  assert.deepEqual(trigger(0x21, SUPER | SHIFT, 10), { trigger: "SUPER + SHIFT + code:10", label: "Super + Shift + 1", code: 10 })
  assert.equal(trigger(0xd6, SUPER, 47).label, "Super + Ö")
  assert.equal(trigger(0x01000030, 0, 67).trigger, "F1")
  // The keypad bit is no modifier of ours.
  assert.equal(trigger(0x01000032, 0x20000000, 69).trigger, "F3")
  assert.equal(trigger(0x01000022, SUPER, 133), null)
  assert.equal(trigger(0x01001103, 0, 108), null)
  assert.deepEqual(trigger(0x41, SHIFT, 38), { error: "plain" })
  assert.deepEqual(trigger(TAB, 0, 23), { error: "plain" })
  assert.deepEqual(trigger(0x01ffffff, SUPER, 0), { error: "unknown" })
  assert.equal(Binds.fromKey(0x41, 0, 38, false).trigger, "A")
})

test("a mouse button becomes a trigger", () => {
  assert.equal(Binds.fromButton(4, SUPER).trigger, "SUPER + mouse:274")
  assert.equal(Binds.fromButton(8, 0).trigger, "mouse:275")
  assert.equal(Binds.fromButton(16, 0).trigger, "mouse:276")
  assert.deepEqual(Binds.fromButton(1, SUPER), { error: "click" })
  assert.deepEqual(Binds.fromButton(2, 0), { error: "click" })
})

test("a trigger from the config", () => {
  assert.equal(Binds.parse("super+Shift + tab").trigger, "SUPER + SHIFT + TAB")
  assert.equal(Binds.parse("CONTROL + XF86Launch5").trigger, "CTRL + XF86Launch5")
  assert.equal(Binds.parse("SUPER + ALT + a").mask, 72)
  assert.equal(Binds.parse("mouse:276").key, "mouse:276")
  for (const bad of ["a", "SHIFT + A", "SPACE", "mouse:272", "mouse:273", "HYPER + A", "SUPER + a b", "SUPER + \"", "", "+", null, 7, {}])
    assert.equal(Binds.parse(bad), null, JSON.stringify(bad))
  assert.equal(Binds.nameOf("SUPER + code:61"), "SUPER_code_61")
  assert.equal(Binds.button("SUPER + mouse:276"), 276)
  assert.equal(Binds.button("F5"), 0)
})

const bind = (modmask, key, keycode, description, dispatcher = "exec", submap = "") => ({ modmask, key, keycode, description, dispatcher, submap })
const binds = Binds.parseList(JSON.stringify([
  bind(64, "W", 0, "Close window", "HL.Dispatcher(close)"), bind(64, "Q", 0, "Close window", "HL.Dispatcher(close)"),
  bind(72, "W", 0, "Close all windows", "HL.Dispatcher(close)"), bind(72, "W", 0, "And say so"),
  bind(8, "TAB", 0, "Next window"), bind(8, "TAB", 0, "Reveal it"), bind(64, "", 10, "Workspace 1"),
  bind(64, "K", 0, "Omabento: Radial menu"), bind(64, "x", 0, "In a submap", "exec", "resize"),
  { ...bind(0, "", 0, "Anything"), catch_all: true }
]))

test("who else has a key", () => {
  assert.deepEqual(Binds.users(binds, "ALT + TAB", 23), ["Next window", "Reveal it"])
  assert.deepEqual(Binds.users(binds, "SUPER + code:10", 0), ["Workspace 1"])
  assert.deepEqual(Binds.users(binds, "SUPER + W", 0), ["Close window"])
  // Ours, and other submaps', are nobody's.
  assert.deepEqual(Binds.users(binds, "SUPER + K", 0), [])
  assert.deepEqual(Binds.users(binds, "SUPER + X", 0), [])
  assert.deepEqual(Binds.parseList("not json"), [])
  assert.equal(Binds.spelled(binds[6]), "SUPER + code:10")
})

test("the keys that close are those that do only that", () => {
  assert.deepEqual(Binds.closers(binds), [{ keys: "SUPER + W", description: "Close window" }, { keys: "SUPER + Q", description: "Close window" }])
})

test("what Hyprland is asked for", () => {
  const entry = { name: "ALT_TAB", trigger: "ALT + TAB", code: 23, description: "Switch windows", replace: true, held: true }
  const want = Binds.wanted("me", [entry, { ...entry, name: "F5", trigger: "F5", code: 71, held: false, follow: true }], { mode: "hold", all: false, apps: { foot: true } }, binds)
  assert.deepEqual(want.keys[0], { name: "ALT_TAB", trigger: "ALT + TAB", description: "Omabento: Switch windows", replaces: ["ALT + TAB"], mods: [64, 108], follow: false })
  assert.deepEqual(want.keys[1].mods, [])
  assert.equal(want.keys[1].follow, true)
  assert.equal(want.guard.keys.length, 2)
  assert.equal(Binds.wanted("me", [], null, binds).guard, null)
  // Not asked to replace, it leaves the others be.
  assert.deepEqual(Binds.wanted("me", [{ ...entry, replace: false }], null, binds).keys[0].replaces, [])
})

test("what Hyprland says", () => {
  assert.deepEqual(Binds.said("omabento,pressed,ALT_TAB"), { what: "pressed", name: "ALT_TAB" })
  assert.deepEqual(Binds.said("omabento,released,ALT_TAB"), { what: "released", name: "ALT_TAB" })
  assert.deepEqual(Binds.said("omabento,at,mouse_276,-640,360"), { what: "at", name: "mouse_276", x: -640, y: 360 })
  assert.deepEqual(Binds.said("omabento,guard,twice,a,b"), { what: "guard", mode: "twice", appId: "a,b" })
  assert.equal(Binds.said("someone,released,x"), null)
  assert.equal(Binds.said("omabento,guard,never,x"), null)
})

test("the user's keys, and changing them", () => {
  const raw = [
    { trigger: "super + a", action: "lock", code: "38", label: "Super + A" }, { trigger: "SUPER + A", action: "box" },
    { trigger: "a", action: "box" }, { trigger: "F5" }, { trigger: "mouse:276", action: "radial", replace: true, later: 1 }
  ]
  const list = Keys.parse(raw)
  assert.deepEqual(list.map(entry => [entry.trigger, entry.action, entry.code, entry.replace]), [["SUPER + A", "lock", 38, false], ["mouse:276", "radial", 0, true]])
  assert.deepEqual(triggers(Keys.withEntry(list, { trigger: "F6", action: "box" }, "")), ["SUPER + A", "mouse:276", "F6"])
  // Another trigger for the same key keeps its place, and one that is taken gives way.
  assert.deepEqual(triggers(Keys.withEntry(list, { trigger: "F6", action: "box" }, "SUPER_A")), ["F6", "mouse:276"])
  assert.deepEqual(triggers(Keys.withEntry(list, { trigger: "mouse:276", action: "box" }, "SUPER_A")), ["mouse:276"])
  assert.deepEqual(Keys.without(list, "SUPER_A"), [{ trigger: "mouse:276", action: "radial", replace: true }])
  assert.equal(Keys.held({ trigger: "ALT + TAB", action: "switcher" }), true)
  assert.equal(Keys.held({ trigger: "mouse:276", action: "switcher" }), false)
  assert.equal(Keys.held({ trigger: "ALT + TAB", action: "box" }), false)
})

test("actions are words", () => {
  assert.equal(Actions.find("window.close").key, "action.window.close")
  assert.deepEqual(Actions.find("screenshot").command, ["omarchy-capture-screenshot"])
  assert.equal(Actions.find("open:notes").page, "notes")
  assert.equal(Actions.find("open:nothing"), null)
  assert.equal(Actions.find("run:  "), null)
  assert.equal(Actions.find("nonsense"), null)
  assert.equal(Actions.find('run:notify-send "hi"').lua, 'hl.exec_cmd("notify-send \\"hi\\"")')
  const press = Actions.find("press:CTRL + SHIFT + C")
  assert.equal(press.detail, "CTRL + SHIFT + C")
  assert.match(press.lua, /mods = "CTRL SHIFT", key = "C", state = "down".*state = "up"/)
  // What anything that reaches the shell's IPC may ask for.
  for (const id of ["window.close", "screenshot", "open:notes"]) assert.equal(Actions.isFixed(id), true, id)
  for (const id of ["run:true", "press:CTRL + C", "run: x", "nonsense", ""]) assert.equal(Actions.isFixed(id), false, id)
  const none = Actions.choices(() => false).map(action => action.id)
  assert.ok(none.includes("lock") && none.includes("clipboard") && !none.includes("wipe") && !none.includes("open:notes"))
  assert.ok(Actions.FIRST_RADIAL.every(id => Actions.find(id)))
  const all = Actions.choices(() => true).map(action => action.id)
  assert.equal(new Set(all).size, all.length)
})

test("their settings", () => {
  assert.equal(Config.radialItems({}), null)
  assert.deepEqual(Config.radialItems({ radial: { items: ["a", 1, "", ..."bcdefghij"] } }), [..."abcdefgh"])
  assert.equal(Config.guardMode({ guard: { mode: "never" } }), "twice")
  assert.deepEqual(Config.guardApps({ guard: { apps: "foot" } }), [])
  assert.equal(Config.wipeMinutes({ wipe: { minutes: 99 } }), 15)
  assert.deepEqual(Config.keysList({ keys: { list: [1, null, { trigger: "F5" }] } }), [{ trigger: "F5" }])
})
