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
  // What the note was when that was begun.
  property string begun: ""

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
    if (!dirty) begun = document.text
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
    document.write(content, begun)
  }

  // A whole note at once, for `omabento note`.
  function add(content) {
    var words = String(content).trim()
    if (words === "") return false
    single.path = folder + "/" + unusedName()
    single.write(words + "\n", "")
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
    // What is still being written would put it back.
    whenSaved(function() {
      document.drop(root.folder + "/" + file)
      trasher.command = ["gio", "trash", "--", root.folder + "/" + file]
      trasher.running = true
    })
  }

  // Once the note last written is in its file.
  function whenSaved(action) { document.whenSaved(action) }

  StoredFile {
    id: document
    service: root.service
    folder: "data"
    slot: "note"
    path: root.current !== "" ? root.folder + "/" + root.current : ""
    // Not each time a listed one is saved while it is being written.
    onMade: if (root.current === "" || root.names().indexOf(root.current) === -1) root.refresh()
    // Someone else is at work on it too. What is being written here goes on in
    // a note of its own, and theirs stays as it is.
    onMoved: function(path, where) {
      if (path === root.folder + "/" + root.current) root.current = where.slice(root.folder.length + 1)
      root.refresh()
    }
  }
  StoredFile { id: single; service: root.service; folder: "data"; slot: "added"; onMade: root.refresh() }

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
