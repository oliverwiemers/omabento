.pragma library

// ~/.config/omabento/snippets.json: { "version": 1, "snippets": [{ id, name, text, abbreviation }] }
// The abbreviation is for espanso, and most have none.

var MAX_SNIPPETS = 2000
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
  // Saving what was read would throw the rest away.
  if (!list || list.length > MAX_SNIPPETS) return { snippets: [], error: true }

  var seen = {}
  var snippets = []
  for (var i = 0; i < list.length; i++) {
    var entry = list[i]
    if (!entry || typeof entry !== "object" || typeof entry.text !== "string" || entry.text === "") continue
    // Written by hand, an entry may have no id, or a copied one.
    var id = typeof entry.id === "string" && entry.id !== "" && !seen[entry.id] ? entry.id : "entry-" + i
    seen[id] = true
    snippets.push(entryOf(id, entry.name, entry.text, entry.abbreviation))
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

// A single letter, or anything with a space in it, would go off while writing.
function isAbbreviation(text) {
  return /^\S{2,40}$/.test(text)
}

function entryOf(id, name, text, abbreviation) {
  var entry = { id: id, name: nameFor(name, text), text: String(text).slice(0, MAX_TEXT) }
  var short = String(abbreviation || "").trim()
  if (isAbbreviation(short)) entry.abbreviation = short
  return entry
}

function put(snippets, id, name, text, abbreviation) {
  var entry = entryOf(id || newId(), name, text, abbreviation)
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

// The other snippet that has this abbreviation, or null.
function abbreviated(snippets, abbreviation, id) {
  var wanted = String(abbreviation || "").trim()
  for (var i = 0; i < snippets.length; i++)
    if (wanted !== "" && snippets[i].id !== id && snippets[i].abbreviation === wanted) return snippets[i]
  return null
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

// --- espanso -----------------------------------------------------------------
//
// The snippets with an abbreviation as a file of matches for espanso, which
// watches its folder and types them out wherever they are written.

var ESPANSO_HEAD = "# Written by Omabento from its snippets. Changes made here are lost."

// Of a file that is there: whether it is this one, to write over or delete.
function isOurs(text) {
  return String(text).indexOf(ESPANSO_HEAD) === 0
}

// JSON's strings are YAML's too, but for letters YAML wants written out.
function quoted(text) {
  return JSON.stringify(String(text).replace(/[\ud800-\udbff](?![\udc00-\udfff])|(^|[^\ud800-\udbff])[\udc00-\udfff]/g, "$1\ufffd"))
    .replace(/[\u007f-\u009f\u2028\u2029\ufeff\ufffe\uffff]/g, function(letter) {
      return "\\u" + ("000" + letter.charCodeAt(0).toString(16)).slice(-4)
    })
}

// Qt's date formats, as in "d. MMMM yyyy", in the words of strftime.
var DATE_PARTS = {
  d: "%-d", dd: "%d", ddd: "%a", dddd: "%A", M: "%-m", MM: "%m", MMM: "%b", MMMM: "%B", yy: "%y", yyyy: "%Y",
  H: "%-H", HH: "%H", m: "%-M", mm: "%M", s: "%-S", ss: "%S", z: "%3f", zz: "%3f", zzz: "%3f",
  AP: "%p", A: "%p", ap: "%P", a: "%P", t: "%Z"
}
function strftime(format) {
  var text = String(format)
  var bare = text.replace(/'[^']*'/g, "")
  var half = /ap?/i.test(bare)
  return text.replace(/''|'((?:[^']|'')*)'|d{1,4}|M{1,4}|yyyy|yy|h{1,2}|H{1,2}|m{1,2}|s{1,2}|z{1,3}|AP|A|ap|a|t|%/g, function(part, words) {
    if (part === "''") return "'"
    if (words !== undefined) return words.replace(/''/g, "'").replace(/%/g, "%%")
    if (part === "%") return "%%"
    if (part === "h") return half ? "%-I" : "%-H"
    if (part === "hh") return half ? "%I" : "%H"
    return DATE_PARTS[part]
  })
}

// What stands for {{ in espanso, which has variables in those.
function braces(text) {
  return text.replace(/\{\{/g, "\\{\\{").replace(/\}\}/g, "\\}\\}")
}

// formatOf(kind) is the language's own format, locale its name: "de-DE".
function espansoMatch(entry, formatOf, locale) {
  var variables = []
  var reused = {}
  var replace = ""
  var last = 0
  var text = entry.text
  text.replace(PLACEHOLDER, function(whole, kind, format, at) {
    var params = null
    if (kind === "clipboard") {
      if (format !== undefined) return whole
    } else params = { format: strftime(format || formatOf(kind)), locale: locale }
    if (!reused[whole]) {
      reused[whole] = "part" + (variables.length + 1)
      variables.push({ name: reused[whole], type: params ? "date" : "clipboard", params: params })
    }
    replace += braces(text.slice(last, at)) + "{{" + reused[whole] + "}}"
    last = at + whole.length
    return whole
  })
  replace += braces(text.slice(last))

  var lines = ["  - trigger: " + quoted(entry.abbreviation), "    label: " + quoted(entry.name), "    replace: " + quoted(replace)]
  if (variables.length > 0) lines.push("    vars:")
  variables.forEach(function(variable) {
    lines.push("      - name: " + variable.name, "        type: " + variable.type)
    if (variable.params)
      lines.push("        params:", "          format: " + quoted(variable.params.format), "          locale: " + quoted(variable.params.locale))
  })
  return lines
}

function espansoFile(snippets, formatOf, locale) {
  var taken = {}
  var lines = [ESPANSO_HEAD]
  var matches = snippets.filter(function(entry) {
    if (!entry.abbreviation || taken[entry.abbreviation]) return false
    taken[entry.abbreviation] = true
    return true
  })
  if (matches.length === 0) return ESPANSO_HEAD + "\nmatches: []\n"
  lines.push("matches:")
  matches.forEach(function(entry) { lines = lines.concat(espansoMatch(entry, formatOf, locale)) })
  return lines.join("\n") + "\n"
}
