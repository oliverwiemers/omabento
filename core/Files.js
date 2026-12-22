.pragma library

// Paths, addresses and sizes, for every tool that shows files.

// Percent-encoded, slash by slash.
function toUrl(path) {
  return "file://" + String(path).split("/").map(encodeURIComponent).join("/")
}

// The path behind a file address of this machine, "" for anything else.
function fromUrl(url) {
  var match = /^file:\/\/(localhost)?(\/[^?#]*)/i.exec(String(url || "").trim())
  if (!match) return ""
  try { return decodeURIComponent(match[2]) } catch (e) { return "" }
}

function name(path) {
  var parts = String(path).split("/").filter(function(part) { return part !== "" })
  return parts.length > 0 ? parts[parts.length - 1] : "/"
}

function folder(path) {
  var cut = String(path).replace(/\/+$/, "").lastIndexOf("/")
  return cut <= 0 ? "/" : path.slice(0, cut)
}

var KINDS = [
  { glyph: "󰋩", picture: true, endings: ["png", "jpg", "jpeg", "webp", "gif", "bmp", "avif", "heic", "jxl", "svg", "tif", "tiff"] },
  { glyph: "󰎁", endings: ["mp4", "mkv", "webm", "mov", "avi", "m4v"] },
  { glyph: "󰝚", endings: ["mp3", "flac", "ogg", "opus", "wav", "m4a", "aac"] },
  { glyph: "󰈦", endings: ["pdf"] },
  { glyph: "󰗄", endings: ["zip", "gz", "xz", "zst", "bz2", "7z", "rar", "tar", "tgz", "iso", "deb", "rpm"] },
  { glyph: "󰈙", endings: ["txt", "md", "odt", "doc", "docx", "rtf", "epub", "html", "csv", "json", "xlsx", "ods", "pptx", "odp"] }
]

function ending(path) {
  var match = /[^.]\.([a-z0-9]+)$/i.exec(name(path))
  return match ? match[1].toLowerCase() : ""
}

function kind(path) {
  var last = ending(path)
  for (var i = 0; i < KINDS.length; i++) if (KINDS[i].endings.indexOf(last) !== -1) return KINDS[i]
  return null
}

function glyph(path, directory) {
  if (directory) return "󰉋"
  var known = kind(path)
  return known ? known.glyph : "󰈤"
}

// Worth a preview, and small enough to read for one.
function hasPreview(path, size) {
  return ["png", "jpg", "jpeg", "webp", "gif"].indexOf(ending(path)) !== -1 && size > 0 && size <= 30000000
}

// One line of libexec/picture.py: { of, picture }, picture "" if it is none.
function parsePicture(line) {
  var raw = null
  try { raw = JSON.parse(String(line || "")) } catch (e) {}
  var picture = raw ? String(raw.picture || "") : ""
  return { of: raw && raw.of >= 0 ? Number(raw.of) : -1,
           picture: picture.length < 4000000 && /^data:image\/png;base64,[A-Za-z0-9+\/]/.test(picture) ? picture : "" }
}

// { value, unit, decimals } in the decimal units Omarchy's Files uses.
function size(bytes) {
  var units = ["B", "kB", "MB", "GB", "TB"]
  var value = Math.max(0, Number(bytes) || 0)
  var unit = 0
  // 999.6 kB would be shown as 1000 kB.
  while (value >= 999.5 && unit < units.length - 1) { value /= 1000; unit++ }
  return { value: value, unit: units[unit], decimals: unit >= 2 && value < 99.95 ? 1 : 0 }
}
