.pragma library

// What a key types when it is tapped, and which modifier it is while it is
// held. The words are keyd's, and libexec/system.py takes no others; "same" is
// the key as it is.
//
// A rule is { tap, hold }, and rules are by key: { capslock: { tap: "esc", hold: "control" } }

// As they lie on the keyboard.
var KEYS = ["capslock", "tab", "esc", "space", "leftshift", "leftcontrol", "leftmeta", "leftalt", "rightalt", "rightmeta",
  "compose", "rightcontrol", "rightshift"]
var TAPS = ["same", "esc", "enter", "tab", "backspace", "delete", "capslock", "compose", "none"]
var HOLDS = ["same", "control", "meta", "alt", "shift", "altgr", "hyper"]
// What a modifier is anyway.
var OWN = {
  leftshift: "shift", rightshift: "shift", leftcontrol: "control", rightcontrol: "control",
  leftmeta: "meta", rightmeta: "meta", leftalt: "alt", rightalt: "altgr"
}

// What a key can become. Without a space, nobody gets a password typed.
function choices(key, part) {
  if (part === "hold") return HOLDS.filter(function(hold) { return hold !== OWN[key] })
  if (key === "space") return ["same"]
  return TAPS.filter(function(tap) { return tap !== key && (tap !== "none" || !OWN[key]) })
}

function get(rules, key) { return rules[key] || { tap: "same", hold: "same" } }

function set(rules, key, part, value) {
  var next = {}
  KEYS.forEach(function(name) {
    var rule = get(rules, name)
    var entry = name !== key ? rule : part === "tap" ? { tap: value, hold: rule.hold } : { tap: rule.tap, hold: value }
    if (entry.tap !== "same" || entry.hold !== "same") next[name] = entry
  })
  return next
}

// As libexec/system.py takes them.
function words(rules) {
  return KEYS.filter(function(key) { return !!rules[key] }).map(function(key) { return key + ":" + rules[key].tap + ":" + rules[key].hold })
}

function same(a, b) { return words(a).join(" ") === words(b).join(" ") }

// What system.py says about keyd: { installed, running, others, rules }.
function parse(text) {
  var raw = null
  try { raw = JSON.parse(text) } catch (e) {}
  if (!raw || typeof raw !== "object") return null
  var rules = {}
  ;(Array.isArray(raw.rules) ? raw.rules : []).forEach(function(entry) {
    if (Array.isArray(entry) && KEYS.indexOf(entry[0]) !== -1 && TAPS.indexOf(entry[1]) !== -1 && HOLDS.indexOf(entry[2]) !== -1)
      rules[entry[0]] = { tap: entry[1], hold: entry[2] }
  })
  return {
    installed: raw.installed === true, running: raw.running === true, rules: rules,
    others: (Array.isArray(raw.others) ? raw.others : []).map(String)
  }
}
