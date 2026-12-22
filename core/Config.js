.pragma library

// ~/.config/omabento/config.json. Everything is optional: what is missing or
// out of range falls back to the defaults here, and keys Omabento doesn't
// know are kept, so a newer version's settings survive an older one.
var DEFAULTS = {
  version: 1,
  tools: {},
  timer: { workMinutes: 25, breakMinutes: 5, longBreakMinutes: 15, rounds: 4, sound: true },
  snippets: { espanso: false },
  links: { auto: false },
  shelf: { keep: false },
  downloads: { notify: false },
  audio: { auto: false, outputs: [], inputs: [] },
  devices: { warnAt: 20, bluetoothOffAsleep: false },
  music: { lyrics: false, bar: "off" },
  ports: { udp: false },
  processes: { sort: "cpu" },
  keys: { list: [] },
  radial: { items: null },
  switcher: { workspace: false },
  guard: { mode: "twice", all: false, apps: [] },
  wipe: { minutes: 2 }
}

function isObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value)
}

function clone(value) {
  return JSON.parse(JSON.stringify(value))
}

// { config, error }: error is true when there is text that isn't a JSON
// object. The caller must then not write the file, or a typo in a hand-edited
// config would cost the user all of it.
function parse(text) {
  var source = String(text || "").trim()
  if (source === "") return { config: {}, error: false }
  try {
    var parsed = JSON.parse(source)
    if (isObject(parsed)) return { config: parsed, error: false }
  } catch (e) {}
  return { config: {}, error: true }
}

function bounded(value, min, max, fallback) {
  var number = Number(value)
  if (value === null || value === "" || typeof value === "boolean" || !isFinite(number)) return fallback
  return Math.max(min, Math.min(max, Math.round(number)))
}

function section(raw, name) {
  return isObject(raw) && isObject(raw[name]) ? raw[name] : {}
}

function timerSettings(raw) {
  var given = section(raw, "timer")
  var base = DEFAULTS.timer
  return {
    workMinutes: bounded(given.workMinutes, 1, 180, base.workMinutes),
    breakMinutes: bounded(given.breakMinutes, 1, 60, base.breakMinutes),
    longBreakMinutes: bounded(given.longBreakMinutes, 1, 120, base.longBreakMinutes),
    rounds: bounded(given.rounds, 1, 12, base.rounds),
    sound: typeof given.sound === "boolean" ? given.sound : base.sound
  }
}

function snippetsEspanso(raw) { return section(raw, "snippets").espanso === true }
function linksAuto(raw) { return section(raw, "links").auto === true }
function shelfKeep(raw) { return section(raw, "shelf").keep === true }
function downloadsNotify(raw) { return section(raw, "downloads").notify === true }
function devicesSleepOff(raw) { return section(raw, "devices").bluetoothOffAsleep === true }
// In percent; 0 never warns.
function devicesLimit(raw) { return bounded(section(raw, "devices").warnAt, 0, 50, DEFAULTS.devices.warnAt) }
function audioAuto(raw) { return section(raw, "audio").auto === true }

// The favourite first, as { name, label }. kind is "outputs" or "inputs".
function audioOrder(raw, kind) {
  var given = section(raw, "audio")[kind]
  var seen = {}
  return (Array.isArray(given) ? given : []).filter(function(entry) {
    if (!isObject(entry) || typeof entry.name !== "string" || entry.name === "" || seen[entry.name] === true) return false
    seen[entry.name] = true
    return true
  }).slice(0, 50).map(function(entry) {
    return { name: entry.name, label: typeof entry.label === "string" ? entry.label.slice(0, 100) : "" }
  })
}

function musicLyrics(raw) { return section(raw, "music").lyrics === true }
// What the bar shows of it: "", "song" or "level".
function musicBar(raw) {
  var given = section(raw, "music").bar
  return given === "song" || given === "level" ? given : ""
}

function portsUdp(raw) { return section(raw, "ports").udp === true }
function processSort(raw) { return section(raw, "processes").sort === "memory" ? "memory" : "cpu" }

function texts(value, longest, most) {
  return (Array.isArray(value) ? value : []).filter(function(text) {
    return typeof text === "string" && text.trim() !== "" && text.length <= longest
  }).slice(0, most)
}

function keysList(raw) {
  var given = section(raw, "keys").list
  return (Array.isArray(given) ? given : []).filter(isObject).slice(0, 100)
}
// null while the user hasn't touched it.
function radialItems(raw) {
  var given = section(raw, "radial").items
  return Array.isArray(given) ? texts(given, 2000, 8) : null
}
function switcherWorkspace(raw) { return section(raw, "switcher").workspace === true }
function guardMode(raw) { return section(raw, "guard").mode === "hold" ? "hold" : "twice" }
function guardAll(raw) { return section(raw, "guard").all === true }
function guardApps(raw) { return texts(section(raw, "guard").apps, 200, 200) }
function wipeMinutes(raw) { return bounded(section(raw, "wipe").minutes, 1, 15, DEFAULTS.wipe.minutes) }

// A tool is on unless it was switched off.
function toolEnabled(raw, id) {
  return section(raw, "tools")[id] !== false
}

// A copy of raw with section.key set, touching nothing else.
function withValue(raw, sectionName, key, value) {
  var next = clone(isObject(raw) ? raw : {})
  if (next.version === undefined) next.version = DEFAULTS.version
  if (!isObject(next[sectionName])) next[sectionName] = {}
  next[sectionName][key] = value
  return next
}

function serialize(raw) {
  return JSON.stringify(raw, null, 2) + "\n"
}
