import QtQuick
import Quickshell.Io
import "../../core"
import "Model.js" as Model

// Notes are Markdown files in a folder, one each. What is typed is saved
// here, not by the page, so it is kept however the panel goes away.
Item {
  id: root

  required property var service
  readonly property string folder: service.dataDir + "/notes"

  property var list: []
  // The file name of the note being edited, "" for none. A new note has a
  // name before it has a file: that comes with its first words.
  property string current: ""
  readonly property string text: current !== "" ? document.text : ""
  property var unsaved: null
  readonly property bool dirty: unsaved !== null

  function refresh() {
    if (lister.running) again = true
    else lister.running = true
  }
  property bool again: false

  function names() { return list.map(function(note) { return note.file }) }

  function openNote(file) {
    flush()
    if (Model.validName(file)) current = file
  }

  function newNote() {
    flush()
    current = unusedName()
  }

  // Two in one second must not share a file, though neither is listed yet.
  function unusedName() {
    var name = Model.newName(new Date(), names().concat(added))
    added = added.concat([name]).slice(-20)
    return name
  }
  property var added: []

  function closeNote() {
    flush()
    current = ""
    refresh()
  }

  function edit(content) {
    unsaved = content
    saveSoon.restart()
  }

  function flush() {
    saveSoon.stop()
    if (unsaved === null || current === "") return
    var content = unsaved
    unsaved = null
    // No file for a note nothing was ever written in.
    if (content === "" && document.text === "") return
    document.write(content)
  }

  // A whole note at once, for `omabento note`.
  function add(content) {
    var words = String(content).trim()
    if (words === "") return false
    single.path = folder + "/" + unusedName()
    single.write(words + "\n")
    return true
  }

  // To the trash, never gone for good.
  function remove(file) {
    if (!Model.validName(file) || trasher.running) return
    if (current === file) {
      saveSoon.stop()
      unsaved = null
      current = ""
    }
    trasher.command = ["gio", "trash", "--", folder + "/" + file]
    trasher.running = true
  }

  StoredFile {
    id: document
    path: root.current !== "" ? root.folder + "/" + root.current : ""
    onMade: root.refresh()
  }
  StoredFile { id: single; onMade: root.refresh() }

  Timer { id: saveSoon; interval: 600; onTriggered: root.flush() }

  Process {
    id: lister
    command: root.service.helper(["notes", root.folder])
    stdout: StdioCollector { onStreamFinished: root.list = Model.parseList(text) }
    onExited: {
      if (!root.again) return
      root.again = false
      Qt.callLater(root.refresh)
    }
  }

  Process {
    id: trasher
    onExited: function(code) {
      if (code !== 0) root.service.notify("󰎞", root.service.t("notes.trashFailed"), root.folder, false)
      root.refresh()
    }
  }

  Component.onDestruction: {
    flush()
    document.settle()
  }
}
