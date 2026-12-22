import QtQuick
import Quickshell.Io
import "../../core/Config.js" as Config
import "Model.js" as Model

// Cleans links on request, and on every copy when that is switched on. Only
// then does anything watch the clipboard.
Item {
  id: root

  required property var service
  readonly property bool auto: Config.linksAuto(service.config)

  // What the last automatic clean took off, for the page to show.
  property var lastRemoved: []

  function setAuto(on) { service.setValue("links", "auto", on) }

  function cleaned(text) { return Model.clean(text).url }

  function copy(text) { writer.send("write", text) }

  // Only while the clipboard still holds `from`: something copied in the
  // meantime is not ours to replace.
  function replace(from, to) {
    writer.send("replace", JSON.stringify({ from: from, to: to }))
  }

  // Hands the clipboard's text to `done`, "" when there is none to read.
  function readClipboard(done) {
    if (reader.running) return
    reader.done = done
    reader.running = true
  }

  function cleanClipboard() {
    readClipboard(function(text) {
      var result = Model.clean(text)
      if (result.changed) root.replace(text, result.url)
    })
  }

  function textOf(line) {
    try {
      var parsed = JSON.parse(String(line).slice(0, 700000))
      return parsed && typeof parsed.text === "string" ? parsed.text : ""
    } catch (e) { return "" }
  }

  Process {
    id: writer
    property var waiting: []
    property string request: ""

    function send(verb, text) {
      waiting = waiting.concat([{ verb: verb, text: text }])
      next()
    }
    function next() {
      if (running || waiting.length === 0) return
      request = waiting[0].text
      command = root.service.clipboardCommand([waiting[0].verb])
      waiting = waiting.slice(1)
      stdinEnabled = true
      running = true
    }

    onStarted: {
      write(request)
      request = ""
      stdinEnabled = false
    }
    onExited: Qt.callLater(next)
  }

  Process {
    id: reader
    property var done: null
    command: root.service.clipboardCommand(["read"])
    stdout: StdioCollector {
      onStreamFinished: {
        var next = reader.done
        reader.done = null
        if (next) next(root.textOf(text))
      }
    }
  }

  Process {
    id: watcher
    running: root.auto
    // It would outlive a shell that crashes.
    command: ["setpriv", "--pdeathsig", "TERM", "wl-paste", "--type", "text", "--watch"].concat(root.service.clipboardCommand(["watched"]))
    stdout: SplitParser {
      onRead: function(line) {
        var text = root.textOf(line)
        var result = Model.clean(text)
        if (!result.changed) return
        root.lastRemoved = result.removed
        root.replace(text, result.url)
      }
    }
    onExited: if (root.auto) again.restart()
  }

  // It ends with the compositor's clipboard; try again, but not in a spin.
  Timer {
    id: again
    interval: 5000
    onTriggered: watcher.running = Qt.binding(function() { return root.auto })
  }
}
