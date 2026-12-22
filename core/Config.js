.pragma library

// ~/.config/omabento/config.json. Everything is optional: what is missing or
// out of range falls back to the defaults here, and keys Omabento doesn't
// know are kept, so a newer version's settings survive an older one.
var DEFAULTS = {
  version: 1,
  tools: {},
  timer: { workMinutes: 25, breakMinutes: 5, longBreakMinutes: 15, rounds: 4, sound: true },
  links: { auto: false },
  ports: { udp: false },
  processes: { sort: "cpu" }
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

function linksAuto(raw) { return section(raw, "links").auto === true }
function portsUdp(raw) { return section(raw, "ports").udp === true }
function processSort(raw) { return section(raw, "processes").sort === "memory" ? "memory" : "cpu" }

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
