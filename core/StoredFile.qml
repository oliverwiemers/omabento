import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

// A small text file Omabento reads and writes. `text` follows changes made
// elsewhere, such as an editor or a dotfiles checkout, and is right as soon
// as write() returns. The file is, a moment later.
//
// Nobody else can read it. Quickshell can't choose a file's permissions, so
// libexec/private.py does all the writing: into a folder only the user can
// write to, and private from the first byte on.
QtObject {
  id: root

  required property var service
  // Which of Omabento's folders it is in: "config", "data" or "state". Nothing
  // is written before private.py has found that one fit. "" is a folder of
  // another program's, which private.py looks at each time.
  property string folder: ""
  // Its name in the folder for what is left at the end, see settle(). "" is
  // for what can be made again.
  property string slot: ""
  property string path: ""

  // { path: content } of what is still on its way there, and of that, what
  // couldn't be written. It is tried again with the next change.
  property var coming: ({})
  property var refused: ({})
  readonly property string text: coming[path] !== undefined ? coming[path] : reader.text

  readonly property bool allowed: folder === "" || service.fit[folder] === true
  onAllowedChanged: if (allowed) make()

  // private.py has written a file.
  signal made(string path)

  function write(content) {
    if (path === "") return
    expect(path, content)
    refused = ({})
    if (allowed) make()
    // Perhaps it has been put right since.
    else service.checkStorage()
  }

  // Does it once everything is written that can be.
  function whenSaved(action) {
    if (waiting()) after.push(action)
    else action()
  }
  property var after: []

  // It is no longer wanted, though it couldn't be written.
  function drop(place) {
    if (coming[place] === undefined) return
    expect(place)
    service.saved(place, true)
  }

  // The next one to write.
  function waiting() {
    if (allowed) for (var place in coming) if (refused[place] !== coming[place]) return place
    return ""
  }

  function expect(place, content) { coming = changed(coming, place, content) }
  function changed(all, place, content) {
    var next = ({})
    for (var other in all) next[other] = all[other]
    if (content === undefined) delete next[place]
    else next[place] = content
    return next
  }

  function make() {
    if (maker.running) return
    var place = waiting()
    if (place === "") {
      var actions = after
      after = []
      actions.forEach(function(action) { action() })
      return
    }
    maker.content = coming[place]
    maker.place = place
    maker.running = true
  }

  readonly property Process maker: Process {
    property string place: ""
    property string content: ""
    command: root.service.program("private.py", ["write", place])
    stdinEnabled: true
    onStarted: {
      // The zero byte says that this was all of it.
      write(content + "\u0000")
      stdinEnabled = false
    }
    onExited: function(code) {
      stdinEnabled = true
      if (code !== 0) root.refused = root.changed(root.refused, place, content)
      else {
        if (place === root.path) root.reader.reread()
        // Unless there is something newer to write by now.
        if (root.coming[place] === content) root.expect(place)
        root.made(place)
      }
      root.service.saved(place, code === 0)
      Qt.callLater(root.make)
    }
  }

  // There is no more time: hands what is on its way to private.py, which brings
  // it there now or, should it be stopped as well, when Omabento starts again.
  // This has to be done by the time the shell is gone, so Quickshell writes it:
  // to a file that is private already, in a folder nobody else can enter.
  readonly property string leftover: slot !== "" && service.fit.unsaved === true ? service.stateDir + "/unsaved/" + slot : ""
  readonly property var delivery: service.storage("deliver")
  function settle() {
    var left = coming
    coming = ({})
    if (leftover === "" || Object.keys(left).length === 0) return
    maker.running = false
    writer.path = leftover
    writer.setText(JSON.stringify(left))
    Quickshell.execDetached(delivery)
  }
  Component.onDestruction: settle()

  readonly property WatchedFile reader: WatchedFile { path: root.path }

  readonly property FileView writer: FileView {
    preload: false
    printErrors: false
    atomicWrites: true
    blockWrites: true
  }
}
