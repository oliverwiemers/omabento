.pragma library

// What could go, from the lines system.py cleanup prints.

var KINDS = ["trash", "uninstalled", "packages", "orphans", "journal", "cache"]
var GLYPHS = { trash: "󰩺", uninstalled: "󰏖", packages: "󰏖", orphans: "󰏗", journal: "󰧮", cache: "󰃨" }

function kindOf(id) { return String(id).split(":")[0] }

// One line as a row, { done: true } at the end, or null.
function parse(line) {
  var raw = null
  try { raw = JSON.parse(String(line || "")) } catch (e) { return null }
  if (raw && raw.done === true) return { done: true }
  if (!raw || typeof raw.id !== "string" || KINDS.indexOf(kindOf(raw.id)) === -1) return null
  return {
    key: raw.id, kind: kindOf(raw.id), name: raw.id.slice(kindOf(raw.id).length + 1),
    size: Number(raw.size) || 0, count: Number(raw.count) || 0, by: String(raw.by || ""),
    names: Array.isArray(raw.names) ? raw.names.map(String) : []
  }
}

function sorted(rows) {
  return rows.slice().sort(function(a, b) { return b.size - a.size || (a.key < b.key ? -1 : 1) })
}

// A cache in use isn't on offer.
function total(rows) {
  return rows.reduce(function(sum, row) { return sum + (row.by === "" ? row.size : 0) }, 0)
}

// { result, freed, by, message } from system.py clean.
function parseResult(text) {
  try {
    var raw = JSON.parse(String(text || ""))
    return { result: String(raw.result), freed: Number(raw.freed) || 0, by: String(raw.by || ""), message: String(raw.message || "") }
  } catch (e) { return { result: "failed", freed: 0, by: "", message: "" } }
}
