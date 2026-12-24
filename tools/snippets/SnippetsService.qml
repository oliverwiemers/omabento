import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "../../core"
import "../../core/Config.js" as Config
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

  function save(id, name, text, abbreviation) {
    if (broken || String(text).trim() === "") return false
    store.write(Model.serialize(Model.put(list, id, name, text, abbreviation)))
    return true
  }

  function remove(id) { if (!broken) store.write(Model.serialize(Model.remove(list, id))) }

  // How the language writes a date, a time, or both.
  function formatOf(kind) {
    var locale = Qt.locale(Commons.I18n.formatLocale)
    var date = locale.dateFormat(Locale.ShortFormat)
    var time = locale.timeFormat(Locale.ShortFormat)
    return kind === "date" ? date : kind === "time" ? time : date + " " + time
  }
  function formatDate(kind, format) {
    return Qt.locale(Commons.I18n.formatLocale).toString(new Date(), format || formatOf(kind))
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

  StoredFile { id: store; service: root.service; folder: "config"; slot: "snippets"; path: root.service.configDir + "/snippets.json" }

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

  // --- espanso -------------------------------------------------------------
  //
  // It types a snippet out where its abbreviation is written. Omabento only
  // keeps a file of matches for it, and touches nothing else of its settings.

  readonly property bool typing: Config.snippetsEspanso(service.config)
  readonly property string espansoFolder: service.configDir.replace(/[^\/]*$/, "espanso")
  readonly property string matches: espansoFolder + "/match/omabento.yml"
  // Someone else's file of that name stays as it is.
  readonly property bool taken: written.text !== "" && !Model.isOurs(written.text)
  // { state: "missing", "stopped" or "running", layout, layoutSet }, or null
  // before it was asked.
  property var espanso: null

  function setTyping(on) {
    if (!service.setValue("snippets", "espanso", on)) return
    if (on) look()
    else retire()
  }
  // The tool goes, or the switch: nothing is typed out any more.
  function retire() { if (written.text !== "" && !taken) service.run(["rm", "-f", "--", matches]) }

  StoredFile {
    id: written
    service: root.service
    path: root.typing ? root.matches : ""
    // Switched off while it was being written.
    onMade: if (!root.typing) root.service.run(["rm", "-f", "--", root.matches])
    onMoved: exporter.restart()
  }
  readonly property string wanted: typing && !broken
    ? Model.espansoFile(list, formatOf, String(Commons.I18n.formatLocale).replace("_", "-")) : ""
  onWantedChanged: exporter.restart()
  // Once the file there has been read, and the list has settled. The first time
  // also when it is right, as it might be open to others.
  property bool closed: false
  Timer {
    id: exporter
    interval: 200
    onTriggered: {
      if (root.wanted === "" || root.taken || root.closed && written.text === root.wanted) return
      root.closed = true
      written.write(root.wanted)
    }
  }

  function look() { if (!asker.running) asker.running = true }
  function start() { if (!starter.running) starter.running = true }

  Process {
    id: asker
    command: ["bash", root.service.libexec + "/espanso.sh", "status"]
    stdout: StdioCollector {
      onStreamFinished: { try { root.espanso = JSON.parse(text) } catch (e) {} }
    }
  }
  Process {
    id: starter
    command: ["bash", root.service.libexec + "/espanso.sh", "start"]
    onExited: function(code) {
      if (code !== 0) root.service.notify("󰅍", "espanso", root.service.t("common.failed").arg("espanso start"), false)
      root.look()
    }
  }
}
