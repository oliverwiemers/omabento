.pragma library

// The windows there are, out of `hyprctl -j clients`, the one used last first.
//
// { key, address, appId, title, workspace, place, minimized, special, width, height }

var MINIMIZED = "special:minimized"
var MOST = 300

function parse(text) {
  var raw = null
  try { raw = JSON.parse(String(text || "")) } catch (e) {}
  return (Array.isArray(raw) ? raw : []).filter(function(client) {
    // A tab of a group that isn't on top is hidden, and comes with the group.
    return client && client.mapped !== false && client.hidden !== true && /^0x[0-9a-f]+$/i.test(String(client.address))
  }).sort(function(a, b) { return order(a) - order(b) }).slice(0, MOST).map(function(client) {
    var workspace = client.workspace || {}
    var name = String(workspace.name || "")
    var size = Array.isArray(client.size) ? client.size : [16, 10]
    return {
      key: client.address,
      address: client.address,
      appId: String(client["class"] || client.initialClass || "").slice(0, 200),
      title: String(client.title || "").slice(0, 300),
      workspace: Number(workspace.id) || 0,
      place: name.indexOf("special:") === 0 ? "" : name,
      minimized: name === MINIMIZED,
      special: name.indexOf("special:") === 0 && name !== MINIMIZED,
      width: Math.max(1, Number(size[0]) || 16),
      height: Math.max(1, Number(size[1]) || 10)
    }
  })
}

// -1 has never had the keyboard.
function order(client) { return client.focusHistoryID >= 0 ? client.focusHistoryID : 1e6 }

// Every program with a window, and those in `more`, by name of its class.
function appIds(windows, more) {
  var seen = Object.create(null)
  return windows.map(function(entry) { return entry.appId }).concat(more).filter(function(appId) {
    if (appId === "" || seen[appId] === true) return false
    seen[appId] = true
    return true
  })
}

// Lua that brings a window to the front. A minimized one comes back to the
// workspace in use, at once, as from Omarchy's dock.
function activate(entry) {
  var target = "window = \"address:" + entry.address + "\""
  var dispatch = function(call) { return "hl.dispatch(hl.dsp." + call + ") " }
  var lua = ""
  if (entry.minimized)
    lua += "local here = hl.get_active_workspace() if here then "
      + dispatch("window.set_prop({ prop = \"no_anim\", value = \"1\", " + target + " })")
      + dispatch("window.move({ workspace = tostring(here.id), " + target + " })")
      + "hl.timer(function() " + dispatch("window.set_prop({ prop = \"no_anim\", value = \"unset\", " + target + " })") + "end, { timeout = 400, type = \"oneshot\" }) end "
  return lua + dispatch("focus({ " + target + " })") + dispatch("window.alter_zorder({ mode = \"top\", " + target + " })").trim()
}

function close(entry) { return "hl.dispatch(hl.dsp.window.close({ window = \"address:" + entry.address + "\" }))" }
