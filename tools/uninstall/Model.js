.pragma library

// Installed programs and the plan for removing one, as system.py prints them.

function read(text) {
  try {
    var raw = JSON.parse(String(text || ""))
    return raw !== null && typeof raw === "object" ? raw : null
  } catch (e) { return null }
}

// Programs with a window first, then the rest, each by name.
function parse(text) {
  var raw = read(text)
  if (!raw || !Array.isArray(raw.programs)) return null
  return raw.programs.filter(function(entry) { return entry && typeof entry.package === "string" }).map(function(entry) {
    return {
      key: entry.package, package: entry.package, name: String(entry.name || entry.package), app: entry.app === true,
      about: String(entry.about || ""), version: String(entry.version || ""), size: Number(entry.size) || 0,
      guard: String(entry.guard || ""), neededBy: Array.isArray(entry.neededBy) ? entry.neededBy.map(String) : []
    }
  }).sort(function(a, b) {
    var first = a.name.toLowerCase()
    var second = b.name.toLowerCase()
    return (b.app - a.app) || (first < second ? -1 : first > second ? 1 : 0)
  })
}

function locked(row) { return row.guard !== "" || row.neededBy.length > 0 }

// { error, by } or { package, packages, running, leftovers }.
function parsePlan(text) {
  var raw = read(text)
  if (!raw) return { error: "failed", by: "" }
  if (raw.error) return { error: String(raw.error), by: String(raw.by || "") }
  if (!Array.isArray(raw.packages) || !Array.isArray(raw.leftovers)) return { error: "failed", by: "" }
  return {
    error: "", by: "", package: String(raw.package),
    packages: raw.packages.map(function(entry) { return { name: String(entry.name), size: Number(entry.size) || 0 } }),
    running: (raw.running || []).map(String),
    leftovers: raw.leftovers.map(function(entry) { return { path: String(entry.path), kind: String(entry.kind), size: Number(entry.size) || 0 } })
  }
}

// Settings and caches go unless told otherwise. What is among the user's
// data may be their own work, so that is for them to tick.
function ticked(plan) {
  return plan.leftovers.filter(function(entry) { return entry.kind !== "data" }).map(function(entry) { return entry.path })
}

function flipped(paths, path) {
  return paths.indexOf(path) === -1 ? paths.concat([path]) : paths.filter(function(one) { return one !== path })
}

function total(plan, chosen) {
  return plan.packages.reduce(function(sum, entry) { return sum + entry.size }, 0)
    + plan.leftovers.reduce(function(sum, entry) { return sum + (chosen.indexOf(entry.path) !== -1 ? entry.size : 0) }, 0)
}

function parseResult(text) {
  var raw = read(text) || {}
  return { result: String(raw.result || "failed"), message: String(raw.message || ""), by: String(raw.by || ""),
           trashed: Number(raw.trashed) || 0, kept: Array.isArray(raw.kept) ? raw.kept.map(String) : [] }
}
