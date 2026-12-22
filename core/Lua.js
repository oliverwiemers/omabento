.pragma library

// Writes values as Lua, for hyprctl. Whatever a window's class, a command or
// a hand-edited config holds, it stays a string over there.

function quote(text) {
  return '"' + String(text).replace(/[\\"\u0000-\u001f\u007f]/g, function(character) {
    if (character === "\\" || character === '"') return "\\" + character
    return "\\" + ("00" + character.charCodeAt(0)).slice(-3)
  }) + '"'
}

function write(value) {
  if (value === null || value === undefined) return "nil"
  if (typeof value === "boolean") return value ? "true" : "false"
  if (typeof value === "number") return isFinite(value) ? String(value) : "0"
  if (Array.isArray(value)) return "{" + value.map(write).join(",") + "}"
  if (typeof value === "object")
    return "{" + Object.keys(value).map(function(key) { return "[" + quote(key) + "]=" + write(value[key]) }).join(",") + "}"
  return quote(value)
}
