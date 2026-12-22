import QtQuick
import "../../core/Config.js" as Config

// Keyboard, pointer and touch do nothing for a while, on a black screen, so
// everything can be wiped. A layer over all monitors takes the lot. It is the
// shell's, so should that ever go, everything works again at once.
Item {
  id: root

  required property var service
  readonly property int minutes: Config.wipeMinutes(service.config)

  property bool running: false
  property int remaining: 0
  property real endsAt: 0

  // 0 is as long as in the settings.
  function start(forMinutes) {
    if (running) return
    var length = forMinutes > 0 ? forMinutes : minutes
    service.close()
    endsAt = Date.now() + length * 60000
    remaining = length * 60
    running = true
  }
  function stop() { running = false }

  Timer {
    interval: 250
    repeat: true
    running: root.running
    onTriggered: {
      root.remaining = Math.max(0, Math.ceil((root.endsAt - Date.now()) / 1000))
      if (root.remaining === 0) root.stop()
    }
  }

  Loader {
    readonly property bool wanted: root.running
    onWantedChanged: if (wanted) setSource(Qt.resolvedUrl("WipeWindows.qml"), { service: root.service, wipe: root }); else source = ""
  }
}
