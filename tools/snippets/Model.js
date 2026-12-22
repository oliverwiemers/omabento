.pragma library

// ~/.config/omabento/snippets.json: { "version": 1, "snippets": [{ id, name, text }] }

var MAX_SNIPPETS = 500
var MAX_NAME = 120
var MAX_TEXT = 100000

function newId() {
  return Date.now().toString(36) + Math.floor(Math.random() * 1679616).toString(36)
}

// { snippets, error }. As with the config, error means the file has content
// this can't read, and must not be written over.
function parse(text) {
  var source = String(text || "").trim()
  if (source === "") return { snippets: [], error: false }
  var raw = null
  try { raw = JSON.parse(source) } catch (e) { return { snippets: [], error: true } }
  var list = Array.isArray(raw) ? raw : (raw && Array.isArray(raw.snippets) ? raw.snippets : null)
  if (!list) return { snippets: [], error: true }

  var seen = {}
  var snippets = []
  for (var i = 0; i < list.length && snippets.length < MAX_SNIPPETS; i++) {
    var entry = list[i]
    if (!entry || typeof entry !== "object" || typeof entry.text !== "string" || entry.text === "") continue
    // Written by hand, an entry may have no id, or a copied one.
    var id = typeof entry.id === "string" && entry.id !== "" && !seen[entry.id] ? entry.id : "entry-" + i
    seen[id] = true
    snippets.push({ id: id, name: nameFor(entry.name, entry.text), text: entry.text.slice(0, MAX_TEXT) })
  }
  return { snippets: snippets, error: false }
}

function serialize(snippets) {
  return JSON.stringify({ version: 1, snippets: snippets }, null, 2) + "\n"
}

function firstLine(text) {
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length; i++)
    if (lines[i].trim() !== "") return lines[i].trim()
  return ""
}

function nameFor(name, text) {
  var given = String(name || "").trim()
  return (given !== "" ? given : firstLine(text)).slice(0, MAX_NAME)
}

function put(snippets, id, name, text) {
  var entry = { id: id || newId(), name: nameFor(name, text), text: String(text).slice(0, MAX_TEXT) }
  var found = false
  var next = snippets.map(function(old) {
    if (old.id !== entry.id) return old
    found = true
    return entry
  })
  return found ? next : next.concat([entry])
}

function remove(snippets, id) {
  return snippets.filter(function(entry) { return entry.id !== id })
}

// By exact name first, then by the only one that starts with it.
function find(snippets, name) {
  var wanted = String(name || "").trim().toLowerCase()
  if (wanted === "") return null
  var starting = []
  for (var i = 0; i < snippets.length; i++) {
    var own = snippets[i].name.toLowerCase()
    if (own === wanted) return snippets[i]
    if (own.indexOf(wanted) === 0) starting.push(snippets[i])
  }
  return starting.length === 1 ? starting[0] : null
}

var PLACEHOLDER = /\{(date|time|datetime|clipboard)(?::([^{}\n]{1,60}))?\}/g

function needsClipboard(text) {
  return /\{clipboard\}/.test(String(text))
}

// Fills {date}, {time}, {datetime}, each also with a format of its own as in
// {date:yyyy-MM-dd}, and {clipboard}. Other braces are left as they are, so
// code can be a snippet. formatDate(kind, format) does the dates.
function expand(text, clipboard, formatDate) {
  return String(text).replace(PLACEHOLDER, function(whole, kind, format) {
    if (kind === "clipboard") return format === undefined ? String(clipboard || "") : whole
    return formatDate(kind, format || "")
  })
}
