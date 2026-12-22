.pragma library
.import "Registry.js" as Registry
.import "Lua.js" as Lua

// What a key, a mouse button or a place in the radial menu can do. An action
// is a word, as it is in config.json and for `omabento run`:
//
//   window.close                 one of ACTIONS
//   screenshot                   one of Omarchy's own tools in the box
//   open:timer                   a tool's page
//   run:some command             a command of the user's
//   press:CTRL + C               keys, for the window in front
//
// The last two are only for keys and the radial menu, where the user has put
// them: `omabento run` refuses them.
//
// Its name is the string action.<id>, or that of the tool or shortcut.
//   tool      only there while this tool is on
//   lua       done by Hyprland
//   command   done by a program
// The rest is Omabento's own, in Service.qml.
var ACTIONS = [
  { id: "box", glyph: "󱒉" },
  { id: "switcher", glyph: "󰖲", tool: "switcher" },
  { id: "radial", glyph: "󰞰", tool: "radial" },
  { id: "shelf", glyph: "󱊔", tool: "shelf" },
  { id: "wipe", glyph: "󰫠", tool: "wipe" },
  { id: "timer.toggle", glyph: "󰐎", tool: "timer" },
  { id: "window.close", glyph: "󰖭", lua: "if omabento and omabento.close then omabento.close() else hl.dispatch(hl.dsp.window.close()) end" },
  { id: "window.minimize", glyph: "󰖰", command: ["omarchy-hyprland-window-minimize"] },
  { id: "window.fullscreen", glyph: "󰊓", lua: "hl.dispatch(hl.dsp.window.fullscreen({ mode = \"maximized\" }))" },
  { id: "window.float", glyph: "󰀽", lua: "hl.dispatch(hl.dsp.window.float({ action = \"toggle\" }))" },
  { id: "workspace.next", glyph: "󰜶", lua: "hl.dispatch(hl.dsp.focus({ workspace = \"m+1\" }))" },
  { id: "workspace.previous", glyph: "󰜳", lua: "hl.dispatch(hl.dsp.focus({ workspace = \"m-1\" }))" },
  { id: "workspace.former", glyph: "󰋚", lua: "hl.dispatch(hl.dsp.focus({ workspace = \"previous_per_monitor\" }))" },
  { id: "media.play", glyph: "󰐎", command: ["omarchy-shell", "media", "playPause"] },
  { id: "media.next", glyph: "󰒭", command: ["omarchy-shell", "media", "next"] },
  { id: "media.previous", glyph: "󰒮", command: ["omarchy-shell", "media", "previous"] },
  { id: "volume.up", glyph: "󰝝", command: ["omarchy-audio-output-volume", "raise"] },
  { id: "volume.down", glyph: "󰝞", command: ["omarchy-audio-output-volume", "lower"] },
  { id: "volume.mute", glyph: "󰝟", command: ["omarchy-audio-output-volume", "mute-toggle"] },
  { id: "microphone.mute", glyph: "󰍭", command: ["omarchy-audio-input-mute"] },
  { id: "menu", glyph: "󰍜", command: ["omarchy-menu"] },
  { id: "lock", glyph: "󰍁", command: ["omarchy-system-lock"] }
]

// What the radial menu starts out with.
var FIRST_RADIAL = ["screenshot", "clipboard", "color", "switcher", "media.play", "window.float", "open:notes", "ocr"]

// { id, glyph, key (of its name), detail, tool, lua, command } or null.
function find(id) {
  var text = String(id || "")
  for (var i = 0; i < ACTIONS.length; i++)
    if (ACTIONS[i].id === text) return Object.assign({ key: "action." + text, detail: "" }, ACTIONS[i])
  for (var j = 0; j < Registry.SHORTCUTS.length; j++) {
    var shortcut = Registry.SHORTCUTS[j]
    if (shortcut.id === text) return { id: text, glyph: shortcut.glyph, key: "shortcut." + text, detail: "", command: shortcut.command }
  }
  var parts = /^(open|run|press):([^]+)$/.exec(text)
  if (!parts || parts[2].trim() === "") return null
  var rest = parts[2].trim()
  if (parts[1] === "open") {
    var tool = Registry.tool(rest)
    return tool ? { id: "open:" + rest, glyph: tool.glyph, key: "tool." + rest + ".name", detail: "", tool: rest, page: rest } : null
  }
  if (parts[1] === "run")
    return { id: "run:" + rest, glyph: "󰆍", key: "", detail: rest, lua: "hl.exec_cmd(" + Lua.quote(rest) + ")" }
  var keys = rest.split("+").map(function(part) { return part.trim() }).filter(function(part) { return part !== "" })
  var key = keys.pop()
  if (!key) return null
  // Down and up apart, as in Omarchy's clipboard bindings: sent as one, the
  // key sometimes stays down.
  var send = function(state) {
    return "hl.dispatch(hl.dsp.send_key_state({ mods = " + Lua.quote(keys.join(" ")) + ", key = " + Lua.quote(key) + ", state = " + Lua.quote(state) + " }))"
  }
  return {
    id: "press:" + keys.concat([key]).join(" + "), glyph: "󰌌", key: "", detail: keys.concat([key]).join(" + "),
    lua: send("down") + " hl.timer(function() " + send("up") + " end, { timeout = 50, type = \"oneshot\" })"
  }
}

// Does the same whoever asks for it.
function isFixed(id) { return find(id) !== null && !/^(run|press):/.test(String(id)) }

// Everything there is to choose from, given which tools are on.
function choices(enabled) {
  var on = function(tool) { return !tool || enabled(tool) }
  return ACTIONS.concat(Registry.SHORTCUTS).map(function(entry) { return find(entry.id) }).concat(
    Registry.toolIds().map(function(id) { return find("open:" + id) })
  ).filter(function(action) { return on(action.tool) })
}
