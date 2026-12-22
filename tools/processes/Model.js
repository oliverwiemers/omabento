.pragma library

// Rows from the lines libexec/helper.py prints.

function parse(text) {
  var raw = null
  try { raw = JSON.parse(String(text || "")) } catch (e) { return null }
  if (!raw || !Array.isArray(raw.processes)) return null
  return raw.processes.filter(function(entry) {
    return entry && typeof entry.pid === "number" && typeof entry.start === "number" && typeof entry.name === "string"
  }).map(function(entry) {
    return {
      // A pid is used again in time; with its start it is one process.
      key: entry.pid + ":" + entry.start,
      pid: entry.pid, start: entry.start, parent: Number(entry.parent) || 0,
      name: entry.name, command: String(entry.command || ""), user: String(entry.user || ""),
      mine: entry.mine === true, guarded: entry.guarded === true,
      cpu: Number(entry.cpu) || 0, memory: Number(entry.memory) || 0
    }
  })
}

function sorted(rows, by) {
  return rows.slice().sort(function(a, b) {
    var first = by === "memory" ? b.memory - a.memory : b.cpu - a.cpu
    var second = by === "memory" ? b.cpu - a.cpu : b.memory - a.memory
    return first || second || a.pid - b.pid
  })
}

// Everything started by pid, and by what it started.
function descendants(rows, pid) {
  var children = {}
  rows.forEach(function(row) { (children[row.parent] = children[row.parent] || []).push(row.pid) })
  var found = []
  var queue = [pid]
  var seen = {}
  seen[pid] = true
  while (queue.length > 0) {
    var next = children[queue.shift()] || []
    for (var i = 0; i < next.length; i++) {
      if (seen[next[i]]) continue
      seen[next[i]] = true
      found.push(next[i])
      queue.push(next[i])
    }
  }
  return found
}

// { value, unit } in the binary units every task manager shows.
function memorySize(bytes) {
  var units = ["B", "KB", "MB", "GB", "TB"]
  var value = Math.max(0, bytes)
  var unit = 0
  while (value >= 1024 && unit < units.length - 1) { value /= 1024; unit++ }
  return { value: value, unit: units[unit], decimals: unit >= 3 ? 1 : 0 }
}
