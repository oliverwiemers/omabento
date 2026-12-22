import QtQuick
import "../../core"
import "../../core/Config.js" as Config
import "../../core/Windows.js" as Windows
import "Model.js" as Model

// Goes through the windows, the one used last first. While its key is held,
// each further press goes on, and letting go of the modifiers picks.
Item {
  id: root

  required property var service
  readonly property bool onlyHere: Config.switcherWorkspace(service.config)

  property var windows: []
  property int index: 0
  property bool shown: false
  // The pictures come a moment later: a quick press only ever changes windows.
  property bool displayed: false
  property bool held: false
  // Asked for the windows; steps taken, and the key let go, before they came.
  property bool pending: false
  property int early: 0
  property bool earlyRelease: false

  function step(delta, withKey) {
    if (shown) index = Model.step(index, windows.length, delta)
    else if (pending && reader.running) early += delta
    else {
      pending = true
      early = delta
      earlyRelease = false
      held = withKey
      reader.read()
    }
  }

  WindowList {
    id: reader
    onDone: {
      root.pending = false
      root.windows = Model.shown(list, root.onlyHere)
      if (root.windows.length === 0) return
      // The first is the window in use.
      root.index = root.windows.length === 1 ? 0 : Model.step(0, root.windows.length, root.early)
      if (root.earlyRelease) {
        root.pick(root.index)
        return
      }
      root.service.close()
      root.shown = true
      if (root.held) patience.restart()
      else root.displayed = true
    }
  }

  function released() {
    if (pending) earlyRelease = held
    else if (shown && held) pick(index)
  }

  Timer { id: patience; interval: 120; onTriggered: root.displayed = root.shown }

  // As they go, Hyprland gives the keyboard back to the window that had it.
  // The one that was picked gets it after that.
  property var chosen: null
  function pick(at) {
    var entry = windows[at]
    if (entry && displayed) {
      chosen = entry
      late.restart()
    } else if (entry) activate(entry)
    hide()
  }
  function settle() {
    late.stop()
    if (chosen) activate(chosen)
    chosen = null
  }
  Timer { id: late; interval: 200; onTriggered: root.settle() }
  Connections {
    target: root.service.compositor
    function onLayerClosed(name) { if (name === "switcher") root.settle() }
  }

  function hide() {
    shown = false
    displayed = false
    held = false
  }
  function activate(entry) { service.run(["hyprctl", "eval", Windows.activate(entry)]) }
  function closeWindow(entry) {
    service.run(["hyprctl", "eval", Windows.close(entry)])
    // It may still ask whether to save, and then stays.
    windows = windows.filter(function(one) { return one.key !== entry.key })
    index = Math.max(0, Math.min(index, windows.length - 1))
    if (windows.length === 0) hide()
  }

  Loader {
    readonly property bool wanted: root.displayed
    onWantedChanged: if (wanted) setSource(Qt.resolvedUrl("SwitcherWindow.qml"), { service: root.service, switcher: root }); else source = ""
  }
}
