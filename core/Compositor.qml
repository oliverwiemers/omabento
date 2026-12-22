import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "Lua.js" as Lua
import "Binds.js" as Binds

// Omabento's keys and its close guard, as Hyprland has them. A config reload
// forgets both, so they are put back after each. While nothing is wanted,
// nothing here runs.
Item {
  id: root

  required property var service

  // [{ name, trigger, code, description, replace, held, follow }], from the keys tool.
  property var keys: []
  // { mode, all, apps }, or null.
  property var guard: null

  readonly property bool wanted: keys.length > 0 || guard !== null
  // Something of ours is in there, as far as we know.
  property bool applied: false
  property string appliedText: ""
  // What Hyprland said last, for telling the user who else uses a key.
  property var binds: []

  signal pressed(string name)
  // Of those that are held or follow the pointer.
  signal released(string name)
  // Where the pointer is, on all monitors as one, while a key that follows it is down.
  signal pointerAt(real x, real y)
  signal guarding(string mode, string appId)
  // One of our own windows is off the screen.
  signal layerClosed(string name)

  readonly property string script: service.libexec + "/hyprland.lua"
  readonly property string owner: Date.now().toString(36) + Math.random().toString(36).slice(2, 8)

  onKeysChanged: soon.restart()
  onGuardChanged: soon.restart()
  // Several changes at once are one, and a reload comes with a few events.
  Timer { id: soon; interval: 80; onTriggered: root.apply() }

  function apply() {
    if (!wanted && !applied) return
    // The config changes for other reasons, too.
    if (applied && JSON.stringify([keys, guard]) === appliedText) return
    if (reader.running || writer.running) {
      soon.restart()
      return
    }
    reader.then = true
    reader.running = true
  }

  // For the page that asks for a key.
  function look() { if (!reader.running) reader.running = true }

  function call(expression) { return service.capped(10000, ["hyprctl", "repl", "return dofile(" + Lua.quote(script) + ")." + expression]) }

  Process {
    id: reader
    property bool then: false
    command: root.service.capped(4000000, ["hyprctl", "-j", "binds"])
    stdout: StdioCollector {
      onStreamFinished: root.binds = Binds.parseList(text)
    }
    onExited: {
      if (!then) return
      then = false
      writer.asked = JSON.stringify([root.keys, root.guard])
      writer.command = root.call("apply(" + Lua.write(Binds.wanted(root.owner, root.keys, root.guard, root.binds)) + ")")
      writer.running = true
    }
  }

  Process {
    id: writer
    property string asked: ""
    stdout: StdioCollector {
      onStreamFinished: {
        var answer = text.trim()
        root.applied = answer === "ok" && root.wanted
        root.appliedText = writer.asked
        // Hyprland's configreloaded brings us back here.
        if (answer === "reload") root.service.run(["hyprctl", "reload", "config-only"])
        else if (answer !== "ok") console.warn("Omabento: Hyprland didn't take the keys: " + answer.slice(0, 300))
      }
    }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event.name === "configreloaded") {
        root.applied = false
        if (root.wanted) soon.restart()
      } else if (event.name === "closelayer") {
        if (event.data.indexOf("omabento-") === 0) root.layerClosed(event.data.slice(9))
      } else if (event.name === "custom") {
        var said = Binds.said(event.data)
        if (!said) return
        if (said.what === "pressed") root.pressed(said.name)
        else if (said.what === "released") root.released(said.name)
        else if (said.what === "at") root.pointerAt(said.x, said.y)
        else if (said.what === "guard") root.guarding(said.mode, said.appId)
      }
    }
  }

  // Nothing here may need the plugin's folder: Omarchy is deleting it when this
  // is because Omabento is removed.
  Component.onDestruction: {
    if (applied) service.run(["bash", "-c", '[[ $(hyprctl repl "$1") != *reload* ]] || hyprctl reload config-only', "omabento",
      "return omabento and omabento.clear and omabento.clear(" + Lua.quote(owner) + ") or \"ok\""])
  }
}
