.pragma library

// Which speakers and microphones there are, and which of them is preferred.
//
// `order` is the user's list, [{ name, label }], the favourite first. `here`
// is what is connected, [{ id, name, label, glyph }]. A name is PipeWire's
// and stays the same for a device in the same socket.

function clean(text) {
  return String(text || "").replace(/\s+/g, " ").replace(/^(built-?in audio)\s+(?=\S)/i, "").replace(/ (output|input)$/i, "").trim().slice(0, 100)
}

function label(nickname, description, name) { return clean(nickname) || clean(description) || clean(name) }

function outputGlyph(name, label) {
  var words = (name + " " + label).toLowerCase()
  if (/head(phone|set)|earbud|airpod/.test(words)) return "󰋋"
  if (/bluez|bluetooth/.test(words)) return "󰂯"
  return /hdmi|displayport/.test(words) ? "󰍹" : "󰓃"
}

function inputGlyph(name, label) {
  var words = (name + " " + label).toLowerCase()
  if (/headset/.test(words)) return "󰋋"
  if (/bluez|bluetooth/.test(words)) return "󰂯"
  return /webcam|camera/.test(words) ? "󰄀" : "󰍬"
}

function parseAvailability(text) {
  var map = {}
  String(text || "").split("\n").forEach(function(line) {
    var parts = line.trim().split("\t")
    if (parts.length >= 2) map[parts[0]] = parts[1] !== "0"
  })
  return map
}

// The whole list: the user's order with what isn't connected in its place,
// then what the list doesn't know yet.
function rows(order, here) {
  var known = {}
  var listed = order.map(function(entry) {
    known[entry.name] = true
    var device = here.filter(function(one) { return one.name === entry.name })[0]
    return device ? row(device, true) : { key: entry.name, name: entry.name, label: entry.label || entry.name, id: -1, glyph: "", present: false }
  })
  return listed.concat(here.filter(function(one) { return !known[one.name] }).map(function(one) { return row(one, true) }))
}

function row(device, present) {
  return { key: device.name, name: device.name, label: device.label, id: device.id, glyph: device.glyph, present: present }
}

// The first in the order that is connected. What the order doesn't know
// yields to what it does.
function preferred(order, here) {
  return rows(order, here).filter(function(entry) { return entry.present })[0] || null
}

// The order after moving a row up (-1) or down (1), or null at the end.
function moved(rows, name, delta) {
  var at = -1
  rows.forEach(function(entry, index) { if (entry.name === name) at = index })
  var to = at + delta
  if (at < 0 || to < 0 || to >= rows.length) return null
  var next = rows.slice()
  next.splice(to, 0, next.splice(at, 1)[0])
  return saved(next)
}

function without(rows, name) { return saved(rows.filter(function(entry) { return entry.name !== name })) }

function saved(rows) { return rows.map(function(entry) { return { name: entry.name, label: entry.label } }) }

// The same devices, in whatever order PipeWire names them.
function signature(here) {
  return here.map(function(one) { return one.name }).sort().join("\n")
}
