.pragma library
.import "../../core/Files.js" as Files

// What lies on the shelf: { id, kind, value }, the newest first. A file is
// only pointed at, never copied; a link and a piece of text are kept whole.
var LIMIT = 60
var LONGEST = 100000

function valid(kind, value) {
  if (typeof value !== "string" || value === "" || value.length > LONGEST) return false
  if (kind === "file") return value.charAt(0) === "/" && value.indexOf("\0") === -1
  if (kind === "link") return /^https?:\/\/\S+$/i.test(value)
  return kind === "text" && value.trim() !== ""
}

function parse(text) {
  var raw = null
  try { raw = JSON.parse(String(text || "")) } catch (e) { return [] }
  return raw && Array.isArray(raw.items) ? put([], raw.items) : []
}

function serialize(items) {
  return JSON.stringify({ items: items.map(function(item) { return { kind: item.kind, value: item.value } }) }, null, 2) + "\n"
}

// `things` ahead of what is there. What was there already moves to the front.
function put(items, things) {
  var seen = {}
  return things.concat(items).filter(function(item) {
    if (!item || !valid(item.kind, item.value)) return false
    var id = item.kind + ":" + item.value
    if (seen[id] === true) return false
    seen[id] = true
    return true
  }).slice(0, LIMIT).map(function(item) {
    return { id: item.kind + ":" + item.value, kind: item.kind, value: item.value }
  })
}

function without(items, ids) {
  return items.filter(function(item) { return ids.indexOf(item.id) === -1 })
}

function lines(uriList) {
  return String(uriList || "").split(/\r?\n/).filter(function(line) { return line !== "" && line.charAt(0) !== "#" })
}

// What was dropped or copied, from its addresses and its text. Browsers send
// both for a link; the address says more.
function things(urls, text) {
  var found = urls.map(function(url) {
    var path = Files.fromUrl(url)
    return path !== "" ? { kind: "file", value: path.length > 1 ? path.replace(/\/+$/, "") : path } : { kind: "link", value: String(url) }
  }).filter(function(item) { return valid(item.kind, item.value) })
  if (found.length > 0) return found
  var words = String(text || "")
  var link = { kind: "link", value: words.trim() }
  if (valid(link.kind, link.value)) return [link]
  return valid("text", words) ? [{ kind: "text", value: words }] : []
}

function address(item) { return item.kind === "file" ? Files.toUrl(item.value) : item.value }

// Files and links go as addresses, and as text for a terminal or an editor.
function mimeData(items) {
  var addresses = items.filter(function(item) { return item.kind !== "text" }).map(address)
  var data = { "text/plain": items.map(function(item) { return item.value }).join("\n") }
  if (addresses.length > 0) data["text/uri-list"] = addresses.join("\r\n") + "\r\n"
  return data
}

function title(item) {
  if (item.kind === "file") return Files.name(item.value)
  if (item.kind === "link") return item.value.replace(/^https?:\/\/(www\.)?/i, "").replace(/\/$/, "").slice(0, 300)
  return item.value.slice(0, 2000).trim().replace(/\s+/g, " ").slice(0, 200)
}

function glyph(item, about) {
  if (item.kind === "link") return "󰌹"
  if (item.kind === "text") return "󰦨"
  return Files.glyph(item.value, !!about && about.directory)
}

// { path: { exists, directory, size, modified } } from system.py files.
function parseFiles(text) {
  var raw = null
  try { raw = JSON.parse(String(text || "")) } catch (e) { return null }
  if (!raw || !Array.isArray(raw.files)) return null
  var about = {}
  raw.files.forEach(function(file) {
    if (file && typeof file.path === "string")
      about[file.path] = { exists: file.exists === true, directory: file.directory === true, size: Number(file.size) || 0, modified: Number(file.modified) || 0 }
  })
  return about
}
