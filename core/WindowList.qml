import QtQuick
import Quickshell.Io
import "Windows.js" as Windows

// Asks Hyprland for its windows; `list` is right when `done` comes.
Process {
  id: root

  property var list: []
  signal done()

  function read() { running = true }

  // A title is anyone's text, and can be of any length.
  command: ["bash", String(Qt.resolvedUrl("../libexec/capped.sh")).replace(/^file:\/\//, ""), "4000000", "hyprctl", "-j", "clients"]
  stdout: StdioCollector {
    onStreamFinished: {
      root.list = Windows.parse(text)
      root.done()
    }
  }
}
