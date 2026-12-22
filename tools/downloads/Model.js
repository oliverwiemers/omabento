.pragma library
.import "../../core/Files.js" as Files

// The download folder: what is in it, what is still on its way, and what has
// just arrived. An entry is { name, size, modified, directory }, modified in
// milliseconds.

// What browsers, curl's friends and torrent programs call a file they are
// still writing.
var PARTIAL = /\.(crdownload|part|partial|download|opdownload|aria2|!qb)$/i
var MOST = 60
var LOOKED_AT = 1000

function isPartial(name) { return PARTIAL.test(name) }

// What it will be called, "" while the browser hasn't said.
function finalName(name) {
  var rest = String(name).replace(PARTIAL, "")
  return /^(Unconfirmed \d+|[0-9a-f-]{36})$/i.test(rest) || rest === "" ? "" : rest
}

function running(entries) { return entries.filter(function(entry) { return !entry.directory && isPartial(entry.name) }) }

function byName(entries) {
  var map = Object.create(null)
  entries.forEach(function(entry) { map[entry.name] = entry })
  return map
}

// The names of the downloads that finished between two looks at the folder.
function finished(before, after) {
  var old = byName(before)
  var now = byName(after)
  var fresh = after.filter(function(entry) {
    var was = old[entry.name]
    // Firefox puts an empty file in the final place first.
    return !isPartial(entry.name) && !entry.directory && entry.size > 0 && (!was || was.size === 0 || was.modified !== entry.modified)
  }).sort(function(a, b) { return b.modified - a.modified })
  var found = []
  running(before).forEach(function(entry) {
    if (now[entry.name]) return
    var name = finalName(entry.name)
    for (var i = 0; i < fresh.length; i++) {
      if (found.indexOf(fresh[i].name) !== -1 || (name !== "" && fresh[i].name !== name)) continue
      found.push(fresh[i].name)
      return
    }
  })
  return found
}

// What the page shows: what is running first, then the newest. `sizes` are
// fresher ones for what is running, by name.
function rows(entries, folder, sizes) {
  var names = byName(entries)
  return entries.filter(function(entry) {
    // The empty file Firefox holds the place with.
    return entry.directory || entry.size > 0 || isPartial(entry.name) || !names[entry.name + ".part"]
  }).map(function(entry) {
    var partial = !entry.directory && isPartial(entry.name)
    return {
      key: entry.name, name: entry.name, title: (partial && finalName(entry.name)) || entry.name,
      path: folder + "/" + entry.name, directory: entry.directory, running: partial, modified: entry.modified,
      size: partial && sizes && sizes[entry.name] !== undefined ? Math.max(sizes[entry.name], entry.size) : entry.size
    }
  }).sort(function(a, b) { return (b.running - a.running) || b.modified - a.modified || (a.name < b.name ? -1 : 1) }).slice(0, MOST)
}

// `stat -c "%s %n"` on the ones that are running.
function parseSizes(text) {
  var sizes = Object.create(null)
  String(text || "").split("\n").forEach(function(line) {
    var match = /^(\d+) (.+)$/.exec(line)
    if (match) sizes[Files.name(match[2])] = Number(match[1])
  })
  return sizes
}
