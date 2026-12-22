const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const load = require("./load.js")

const root = path.join(__dirname, "..")
const Registry = load("core/Registry.js")
const Actions = load("core/Actions.js")
const TapHold = load("tools/taphold/Model.js")
const catalog = code => JSON.parse(fs.readFileSync(path.join(root, "i18n", `${code}.json`), "utf8"))
const english = catalog("en")
const languages = fs.readdirSync(path.join(root, "i18n")).map(file => file.replace(".json", ""))

function sources() {
  return fs.readdirSync(root, { recursive: true })
    .filter(file => /\.(qml|js)$/.test(file) && !/^(tests|dev|\.git)\//.test(file))
    .map(file => fs.readFileSync(path.join(root, file), "utf8")).join("\n")
}

// Keys put together at run time.
const built = [
  ...Registry.TOOLS.flatMap(tool => [`tool.${tool.id}.name`, `tool.${tool.id}.about`]),
  ...Registry.SHORTCUTS.map(shortcut => `shortcut.${shortcut.id}`),
  ...["timer", "pomodoro", "stopwatch"].map(mode => `timer.mode.${mode}`),
  ...["work", "break", "longBreak"].map(phase => `timer.phase.${phase}`),
  ...["workMinutes", "breakMinutes", "longBreakMinutes", "rounds"].map(key => `timer.${key}`),
  ...["now", "minutes", "hours", "days"].map(unit => `time.ago.${unit}`),
  ...["trash", "uninstalled", "packages", "orphans", "journal"].map(kind => `cleanup.${kind}`),
  ...["trash", "uninstalled", "packages", "journal", "cache"].map(kind => `cleanup.${kind}About`),
  ...["settings", "cache", "data"].map(kind => `uninstall.kind.${kind}`),
  ...["omarchy", "system"].map(guard => `uninstall.guard.${guard}`),
  ...Actions.ACTIONS.map(action => `action.${action.id}`),
  ...["274", "275", "276", "other"].map(button => `keys.button.${button}`),
  ...["unknown", "plain", "click"].map(error => `keys.error.${error}`),
  ...TapHold.KEYS.concat(TapHold.TAPS.slice(1, -1)).map(key => `taphold.key.${key}`),
  ...TapHold.HOLDS.slice(1).map(hold => `taphold.hold.${hold}`),
  "guard.twice", "guard.hold", "processes.cpu", "processes.memory", "ports.scope.all", "ports.scope.local", "shelf.kind.link", "shelf.kind.text"
]

test("every string used is in the English catalog, and none is left over", () => {
  const prefixes = [...new Set(Object.keys(english).map(key => key.split(".")[0]))].join("|")
  const written = [...sources().matchAll(new RegExp(`"((?:${prefixes})\\.[A-Za-z.]*[A-Za-z])"`, "g"))].map(match => match[1])
  const used = new Set([...written.filter(key => !Actions.find(key)), ...built])
  assert.deepEqual([...used].filter(key => !(key in english)), [])
  assert.deepEqual(Object.keys(english).filter(key => !used.has(key)), [])
})

test("the catalogs match: keys, plurals and placeholders", () => {
  const forms = value => typeof value === "string" ? [value] : Object.values(value)
  const holes = text => [...new Set(text.match(/%\d/g) || [])].sort().join()
  for (const code of languages) {
    const strings = catalog(code)
    assert.deepEqual(Object.keys(strings), Object.keys(english), code)
    for (const key of Object.keys(english)) {
      assert.equal(typeof strings[key], typeof english[key], `${code} ${key}`)
      for (const text of forms(strings[key])) {
        assert.notEqual(text.trim(), "", `${code} ${key}`)
        assert.equal(holes(text), holes(forms(english[key])[0]), `${code} ${key}`)
      }
    }
  }
})
