.pragma library

var NAME = /^[^\/\0]{1,200}\.md$/

function pad(number) { return number < 10 ? "0" + number : String(number) }

// 2026-12-21-093005.md, with a counter when that second already has a note.
function newName(date, taken) {
  var base = date.getFullYear() + "-" + pad(date.getMonth() + 1) + "-" + pad(date.getDate())
    + "-" + pad(date.getHours()) + pad(date.getMinutes()) + pad(date.getSeconds())
  var name = base + ".md"
  for (var i = 2; taken.indexOf(name) !== -1; i++) name = base + "-" + i + ".md"
  return name
}

function validName(name) {
  return NAME.test(String(name)) && String(name).charAt(0) !== "."
}

// What libexec/helper.py lists, newest first.
function parseList(text) {
  var raw = null
  try { raw = JSON.parse(String(text || "")) } catch (e) { return [] }
  if (!raw || !Array.isArray(raw.notes)) return []
  return raw.notes.filter(function(note) {
    return note && validName(note.file) && typeof note.title === "string" && typeof note.modified === "number"
  }).map(function(note) {
    return { key: note.file, file: note.file, title: note.title.slice(0, 200),
             excerpt: String(note.excerpt || "").slice(0, 300), modified: note.modified }
  })
}

// How long ago, as { key, count } for a plural string, or null for a date.
function age(modified, nowSeconds) {
  var seconds = Math.max(0, nowSeconds - modified)
  if (seconds < 60) return { key: "notes.age.now", count: 0 }
  if (seconds < 3600) return { key: "notes.age.minutes", count: Math.floor(seconds / 60) }
  if (seconds < 86400) return { key: "notes.age.hours", count: Math.floor(seconds / 3600) }
  if (seconds < 7 * 86400) return { key: "notes.age.days", count: Math.floor(seconds / 86400) }
  return null
}
