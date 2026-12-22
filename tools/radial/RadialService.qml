import QtQuick
import Quickshell.Io
import "../../core/Actions.js" as Actions
import "../../core/Config.js" as Config
import "Model.js" as Model

// A ring of actions around the pointer. Opened with a key it also closes with
// it: hold, point, let go. A short press leaves it open for a click.
Item {
  id: root

  required property var service
  readonly property var compositor: service.compositor

  readonly property var chosen: Config.radialItems(service.config)
  readonly property var ids: chosen === null ? Actions.FIRST_RADIAL : chosen
  // With names and glyphs, without what a switched-off tool would do.
  readonly property var items: {
    service.enabledTools
    return ids.map(function(id) { return service.action(id) }).filter(function(found) { return found !== null })
      .map(function(found) { return { id: found.id, glyph: found.glyph, name: service.actionName(found.id) } })
  }

  function save(next) { return service.setValue("radial", "items", next) }

  property bool shown: false
  property bool fading: false
  property bool held: false
  // The window's, while there is one: what the pointer is towards.
  property int aim: -1

  // Hyprland's word on the pointer while the key is down, over all monitors.
  property bool pointerKnown: false
  property real pointerX: 0
  property real pointerY: 0
  Connections {
    target: root.compositor
    function onPointerAt(x, y) {
      root.pointerX = x
      root.pointerY = y
      root.pointerKnown = true
      root.moved()
    }
  }
  signal moved()
  // Without a key, only where it is to begin with.
  Process {
    id: asker
    command: ["hyprctl", "-j", "cursorpos"]
    stdout: StdioCollector {
      onStreamFinished: {
        var at = Model.parse(text)
        if (at && root.shown && !root.held && !root.pointerKnown) root.compositor.pointerAt(at.x, at.y)
      }
    }
  }

  function toggle(withKey) {
    if (shown) {
      close()
      return
    }
    if (items.length === 0) {
      service.open("radial")
      return
    }
    service.close()
    aim = -1
    held = withKey
    pointerKnown = false
    if (!withKey) asker.running = true
    shown = true
  }
  function close() {
    shown = false
    held = false
  }
  function choose(index) {
    var item = items[index]
    close()
    // Once the ring is gone and the window before it has the keyboard back.
    if (item) service.closeThen(function() { root.service.perform(item.id, false) })
  }
  function released() {
    if (!shown || !held) return
    held = false
    if (aim >= 0) choose(aim)
  }

  Loader {
    readonly property bool wanted: root.shown || root.fading
    onWantedChanged: if (wanted) setSource(Qt.resolvedUrl("RadialWindow.qml"), { service: root.service, radial: root }); else source = ""
  }
}
