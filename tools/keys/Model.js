.pragma library
.import "../../core/Binds.js" as Binds

// The user's keys, out of config.json: [{ name, trigger, label, code, action,
// replace }]. What can't be read as a trigger is left out, and left in the file.
function parse(list) {
  var seen = {}
  return list.map(function(raw) {
    var trigger = Binds.parse(raw.trigger)
    if (!trigger || typeof raw.action !== "string" || raw.action.trim() === "" || raw.action.length > 2000) return null
    var name = Binds.nameOf(trigger.trigger)
    if (seen[name]) return null
    seen[name] = true
    var code = Number(raw.code)
    return {
      key: name,
      name: name,
      trigger: trigger.trigger,
      label: typeof raw.label === "string" ? raw.label.slice(0, 60) : "",
      code: code > 0 && code < 1000 ? Math.round(code) : 0,
      action: raw.action,
      replace: raw.replace === true
    }
  }).filter(function(entry) { return entry !== null })
}

function saved(entry) {
  var raw = { trigger: entry.trigger, action: entry.action }
  if (entry.label) raw.label = entry.label
  if (entry.code) raw.code = entry.code
  if (entry.replace) raw.replace = true
  return raw
}

// The list with entry in it, in the place of `former` or of the one that had
// its trigger.
function withEntry(list, entry, former) {
  var name = Binds.nameOf(entry.trigger)
  var placed = false
  var next = []
  list.forEach(function(one) {
    if (one.name !== name && one.name !== former) next.push(saved(one))
    else if (!placed) {
      placed = true
      next.push(saved(entry))
    }
  })
  if (!placed) next.push(saved(entry))
  return next
}

function without(list, name) {
  return list.filter(function(one) { return one.name !== name }).map(saved)
}

// Whether the key stays down while its action goes on: the switcher waits for
// the modifiers to come up.
function held(entry) {
  if (entry.action !== "switcher") return false
  return Binds.parse(entry.trigger).mods.some(function(mod) { return mod.name !== "SHIFT" })
}
