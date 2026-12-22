import QtQuick
import Quickshell.Io
import "Model.js" as Model

// Looks for what takes up space for nothing, and removes it piece by piece.
// It lives here rather than on the page so that a removal is seen through,
// and told of, when the panel closes meanwhile.
Item {
  id: root

  required property var service

  property var rows: []
  property bool loaded: false
  readonly property bool scanning: scanner.running
  readonly property bool working: cleaner.running
  // These ask for a password.
  readonly property bool asking: working && ["packages", "uninstalled", "orphans", "journal"].indexOf(target) !== -1
  property string target: ""
  // What the last removal came to, for the page.
  property var last: null
  property bool watched: false

  function scan() {
    if (scanner.running || cleaner.running) return
    scanner.found = []
    scanner.running = true
  }

  function clean(id) {
    if (cleaner.running) return
    last = null
    target = id
    cleaner.command = service.system(["clean", id])
    cleaner.running = true
  }

  Process {
    id: scanner
    property var found: []
    command: root.service.system(["cleanup"])
    stdout: SplitParser {
      onRead: function(line) {
        var row = Model.parse(line)
        if (!row) return
        if (!row.done) scanner.found = scanner.found.concat([row])
        // The first time, as it comes in; later in one go, so nothing jumps.
        if (row.done || !root.loaded) root.rows = Model.sorted(scanner.found)
        if (row.done) root.loaded = true
      }
    }
  }

  Process {
    id: cleaner
    stdout: StdioCollector {
      onStreamFinished: {
        var result = Model.parseResult(text)
        root.last = result
        if (result.result === "ok" || result.result === "gone") root.rows = root.rows.filter(function(row) { return row.key !== root.target })
        if (!root.watched && result.freed > 0 && (result.result === "ok" || result.result === "partly"))
          root.service.notify("󰃢", root.service.t("cleanup.doneTitle"), root.service.sizeText(result.freed), false)
      }
    }
    onExited: Qt.callLater(root.scan)
  }
}
