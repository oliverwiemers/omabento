.pragma library

// Keys and mouse buttons the way Hyprland writes them: "SUPER + ALT + R",
// "SUPER + code:61", "mouse:276".

// As Hyprland's modmask has them, and the keycodes of the keys that make them.
var MODS = [
  { name: "SUPER", label: "Super", mask: 64, codes: [133, 134], qt: 0x10000000 },
  { name: "CTRL", label: "Ctrl", mask: 4, codes: [37, 105], qt: 0x04000000 },
  { name: "ALT", label: "Alt", mask: 8, codes: [64, 108], qt: 0x08000000 },
  { name: "SHIFT", label: "Shift", mask: 1, codes: [50, 62], qt: 0x02000000 }
]
var ALIASES = { CONTROL: "CTRL", MOD4: "SUPER", WIN: "SUPER", LOGO: "SUPER", META: "SUPER", MOD1: "ALT" }

// Qt's keys with a name of their own. `bare` ones may stand without a
// modifier, as nobody types with them.
var NAMED = {
  0x20: ["SPACE", "Space"], 0x01000000: ["ESCAPE", "Escape"], 0x01000001: ["TAB", "Tab"], 0x01000002: ["TAB", "Tab"],
  0x01000003: ["BACKSPACE", "Backspace"], 0x01000004: ["RETURN", "Enter"], 0x01000006: ["INSERT", "Insert"],
  0x01000007: ["DELETE", "Delete"], 0x01000008: ["PAUSE", "Pause", true], 0x01000009: ["PRINT", "Print", true],
  0x01000010: ["HOME", "Home"], 0x01000011: ["END", "End"], 0x01000012: ["LEFT", "Left"], 0x01000013: ["UP", "Up"],
  0x01000014: ["RIGHT", "Right"], 0x01000015: ["DOWN", "Down"], 0x01000016: ["PAGE_UP", "Page Up"],
  0x01000017: ["PAGE_DOWN", "Page Down"], 0x01000026: ["SCROLL_LOCK", "Scroll Lock", true], 0x01000055: ["MENU", "Menu", true]
}
var FIRST_F = 0x01000030
// Shift, Ctrl, Meta, Alt, the locks, AltGr and the like: keys on the way to a combination.
function isModifier(key) { return (key >= 0x01000020 && key <= 0x01000025) || key === 0x01000053 || key === 0x01000054 || key === 0x01001103 || key === 0x01001120 }

// A key press in the panel: { trigger, label, code }, { error } for one that
// can't be given away, or null while only modifiers are down. Whatever can be
// typed needs a modifier when it is `forTrigger`, or it couldn't be typed any more.
function fromKey(key, modifiers, code, forTrigger) {
  if (isModifier(key)) return null
  var mods = MODS.filter(function(mod) { return (modifiers & mod.qt) !== 0 })
  var name = "", label = "", bare = false
  var named = NAMED[key]
  if (named) {
    name = named[0]
    label = named[1]
    bare = named[2] === true
  } else if (key >= FIRST_F && key < FIRST_F + 24) {
    name = label = "F" + (key - FIRST_F + 1)
    bare = true
  } else if (key >= 0x41 && key <= 0x5a) name = label = String.fromCharCode(key)
  else if (code > 0) {
    // The rest goes by its place on the keyboard, as in Omarchy's own
    // bindings: with Shift, a digit would be another character.
    name = "code:" + code
    label = code >= 10 && code <= 19 ? String((code - 9) % 10) : key > 0x20 && key < 0x10000 ? String.fromCharCode(key) : ""
    bare = label === ""
    if (label === "") label = "Key " + code
  } else return { error: "unknown" }
  // Shift alone is typing, too.
  if (forTrigger && !bare && !mods.some(function(mod) { return mod.name !== "SHIFT" })) return { error: "plain" }
  return {
    trigger: mods.map(function(mod) { return mod.name }).concat([name]).join(" + "),
    label: mods.map(function(mod) { return mod.label }).concat([label]).join(" + "),
    code: code > 0 ? code : 0
  }
}

// Qt numbers the buttons by bits, Linux in a row from 272: left, right,
// middle, and then what the thumb finds. The first two are never given away.
function fromButton(button, modifiers) {
  var number = 272 + Math.round(Math.log(button) / Math.LN2)
  if (!(number > 273 && number < 288)) return { error: "click" }
  var mods = MODS.filter(function(mod) { return (modifiers & mod.qt) !== 0 })
  return { trigger: mods.map(function(mod) { return mod.name }).concat(["mouse:" + number]).join(" + "), label: "", code: 0 }
}

// { mods: [MODS...], key, mask, trigger } from what a config says, or null.
function parse(trigger) {
  if (typeof trigger !== "string") return null
  var parts = trigger.split("+").map(function(part) { return part.trim() }).filter(function(part) { return part !== "" })
  if (parts.length === 0) return null
  var key = parts.pop()
  if (!/^(code:\d{1,3}|mouse:\d{3}|[A-Za-z0-9_]{1,40})$/.test(key) || /^mouse:27[23]$/.test(key)) return null
  if (!/^(code|mouse):/.test(key)) key = /^XF86/i.test(key) ? key : key.toUpperCase()
  var names = parts.map(function(part) { return ALIASES[part.toUpperCase()] || part.toUpperCase() })
  var mods = MODS.filter(function(mod) { return names.indexOf(mod.name) >= 0 })
  if (mods.length !== names.length) return null
  // A letter alone would be lost for writing.
  if (/^[A-Z0-9]$|^(SPACE|RETURN|TAB|BACKSPACE|ESCAPE)$/.test(key) && !mods.some(function(mod) { return mod.name !== "SHIFT" })) return null
  return {
    mods: mods,
    key: key,
    mask: mods.reduce(function(sum, mod) { return sum + mod.mask }, 0),
    trigger: mods.map(function(mod) { return mod.name }).concat([key]).join(" + ")
  }
}

// The button's number, or 0 for a key.
function button(trigger) {
  var match = /mouse:(\d+)$/.exec(trigger)
  return match ? Number(match[1]) : 0
}

function modLabels(trigger) {
  var parsed = parse(trigger)
  return parsed ? parsed.mods.map(function(mod) { return mod.label }) : []
}

// What Hyprland and the shell both know a trigger by.
function nameOf(trigger) { return trigger.replace(/[^A-Za-z0-9]+/g, "_") }

// --- what Hyprland has -------------------------------------------------------

// Out of `hyprctl -j binds`: { mask, key, code, description, closes }
function parseList(text) {
  var raw = null
  try { raw = JSON.parse(String(text || "")) } catch (e) {}
  return (Array.isArray(raw) ? raw : []).filter(function(bind) {
    return bind && bind.submap === "" && !bind.catch_all
  }).map(function(bind) {
    return {
      mask: Number(bind.modmask) || 0,
      key: String(bind.key || ""),
      code: Number(bind.keycode) || 0,
      description: String(bind.description || ""),
      closes: /\(close\)/.test(String(bind.dispatcher))
    }
  })
}

// How to name a binding of Hyprland's to hl.bind and hl.unbind.
function spelled(bind) {
  return MODS.filter(function(mod) { return bind.mask & mod.mask }).map(function(mod) { return mod.name })
    .concat([bind.key !== "" ? bind.key : "code:" + bind.code]).join(" + ")
}

function isOurs(bind) { return bind.description.indexOf("Omabento: ") === 0 }

// The bindings that share a trigger. `code` is the keycode it was picked with:
// one may say TAB and the other code:23.
function sharing(binds, trigger, code) {
  var wanted = parse(trigger)
  if (!wanted) return []
  var number = /^code:/.test(wanted.key) ? Number(wanted.key.slice(5)) : code || 0
  return binds.filter(function(bind) {
    if (isOurs(bind) || bind.mask !== wanted.mask) return false
    return (bind.key !== "" && bind.key.toUpperCase() === wanted.key.toUpperCase()) || (bind.code > 0 && bind.code === number)
  })
}

// Who else answers to it, in words: ["Focus on next window"].
function users(binds, trigger, code) {
  var seen = {}
  return sharing(binds, trigger, code).map(function(bind) { return bind.description }).filter(function(text) {
    if (seen[text]) return false
    seen[text] = true
    return true
  })
}

// Every key that closes a window and does nothing else.
function closers(binds) {
  var byKeys = {}
  binds.forEach(function(bind) {
    var keys = spelled(bind)
    if (!byKeys[keys]) byKeys[keys] = { keys: keys, description: bind.description, all: true }
    if (!bind.closes) byKeys[keys].all = false
  })
  return Object.keys(byKeys).map(function(keys) { return byKeys[keys] }).filter(function(entry) { return entry.all })
    .map(function(entry) { return { keys: entry.keys, description: entry.description } })
}

// What libexec/hyprland.lua takes.
function wanted(owner, keys, guard, binds) {
  return {
    owner: owner,
    keys: keys.map(function(entry) {
      var seen = {}
      var parsed = parse(entry.trigger)
      return {
        name: entry.name,
        trigger: entry.trigger,
        description: "Omabento: " + entry.description,
        replaces: (entry.replace ? sharing(binds, entry.trigger, entry.code) : []).map(spelled).filter(function(text) {
          if (seen[text]) return false
          seen[text] = true
          return true
        }),
        // Any key of any of its modifiers that isn't Shift, which turns the way round.
        mods: entry.held ? parsed.mods.filter(function(mod) { return mod.name !== "SHIFT" })
          .reduce(function(codes, mod) { return codes.concat(mod.codes) }, []) : [],
        follow: entry.follow === true
      }
    }),
    guard: guard ? { mode: guard.mode, all: guard.all, apps: guard.apps, keys: closers(binds) } : null
  }
}

// What Hyprland tells the shell: "omabento,pressed,SUPER_TAB" and
// "omabento,released,SUPER_TAB",
// "omabento,at,mouse_276,640,360" for the pointer, or
// "omabento,guard,twice,firefox". A class may have commas of its own.
function said(data) {
  var match = /^omabento,(pressed|released),(\w+)$/.exec(String(data))
  if (match) return { what: match[1], name: match[2] }
  match = /^omabento,at,(\w+),(-?\d+),(-?\d+)$/.exec(String(data))
  if (match) return { what: "at", name: match[1], x: Number(match[2]), y: Number(match[3]) }
  match = /^omabento,guard,(twice|hold),([^]*)$/.exec(String(data))
  return match ? { what: "guard", mode: match[1], appId: match[2] } : null
}
