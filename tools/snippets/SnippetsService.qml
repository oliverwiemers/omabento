import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "../../core"
import "Model.js" as Model

// The snippets and the pasting of them. They live in a file of their own in
// the config folder, so they can be edited by hand and kept with dotfiles.
Item {
  id: root

  required property var service

  readonly property var parsed: Model.parse(store.text)
  readonly property var list: parsed.snippets
  readonly property bool broken: parsed.error
  readonly property string path: store.path

  function save(id, name, text) {
    if (broken || String(text).trim() === "") return false
    store.write(Model.serialize(Model.put(list, id, name, text)))
    return true
  }

  function remove(id) { if (!broken) store.write(Model.serialize(Model.remove(list, id))) }

  function formatDate(kind, format) {
    var locale = Qt.locale(Commons.I18n.formatLocale)
    var now = new Date()
    if (format !== "") return locale.toString(now, format)
    if (kind === "date") return locale.toString(now, locale.dateFormat(Locale.ShortFormat))
    var time = locale.toString(now, locale.timeFormat(Locale.ShortFormat))
    return kind === "time" ? time : locale.toString(now, locale.dateFormat(Locale.ShortFormat)) + " " + time
  }

  // Pastes into the window that has the keyboard, so the panel must be gone.
  function paste(snippet) {
    if (paster.running || reader.running) return
    if (Model.needsClipboard(snippet.text)) {
      reader.template = snippet.text
      reader.running = true
    } else {
      send(Model.expand(snippet.text, "", formatDate))
    }
  }

  function send(text) {
    paster.content = text
    paster.running = true
  }

  function pasteNamed(name) {
    var snippet = Model.find(list, name)
    if (!snippet) return "error: no snippet called " + name
    service.closeThen(function() { root.paste(snippet) })
    return "ok"
  }

  StoredFile { id: store; path: root.service.configDir + "/snippets.json" }

  Process {
    id: reader
    property string template: ""
    command: root.service.clipboardCommand(["read"])
    stdout: StdioCollector {
      onStreamFinished: {
        var held = ""
        try { held = String(JSON.parse(text).text || "") } catch (e) {}
        root.send(Model.expand(reader.template, held, root.formatDate))
        reader.template = ""
      }
    }
  }

  Process {
    id: paster
    property string content: ""
    command: root.service.clipboardCommand(["paste"])
    stdinEnabled: true
    onStarted: {
      write(content)
      content = ""
      stdinEnabled = false
    }
    onExited: stdinEnabled = true
  }
}
