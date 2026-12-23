import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

// A small text file Omabento reads and writes. `text` follows changes made
// elsewhere, such as an editor or a dotfiles checkout, and is right as soon
// as write() returns. Writing makes the folder when it isn't there yet.
//
// Nobody else can read it. Quickshell keeps the permissions of a file that is
// there, and makes a new one readable for everybody. So libexec/private.py
// makes the new ones, a moment later.
QtObject {
  id: root

  property string path: ""
  // Not in one of Omabento's folders, which are closed to others: then
  // private.py writes it every time.
  property bool outside: false
  // { path: content } of what is still on its way there.
  property var coming: ({})
  readonly property string text: coming[path] !== undefined ? coming[path] : reader.text

  // private.py has written a file.
  signal made(string path)
  signal failed()

  function write(content) {
    if (path === "") return
    if (outside || coming[path] !== undefined || reader.text === "") {
      expect(path, content)
      make()
    } else {
      writer.setText(content)
      reader.reread()
    }
  }

  function reread() { reader.reread() }

  // There is no more time: writes what is on its way at once, into a folder
  // closed to others, and closes the file after that.
  function settle() {
    var left = coming
    coming = ({})
    if (outside) return
    for (var place in left) {
      writer.path = place
      writer.setText(left[place])
      Quickshell.execDetached(["chmod", "600", "--", place])
    }
  }
  Component.onDestruction: settle()

  function expect(place, content) {
    var next = ({})
    for (var other in coming) next[other] = coming[other]
    if (content === undefined) delete next[place]
    else next[place] = content
    coming = next
  }

  function make() {
    if (maker.running) return
    for (var place in coming) {
      maker.place = place
      maker.content = coming[place]
      maker.running = true
      return
    }
  }

  readonly property Process maker: Process {
    property string place: ""
    property string content: ""
    command: ["/usr/bin/python3", "-I", String(Qt.resolvedUrl("../libexec/private.py")).replace(/^file:\/\//, ""), "write", place]
    stdinEnabled: true
    onStarted: {
      write(content)
      stdinEnabled = false
    }
    onExited: function(code) {
      stdinEnabled = true
      if (place === root.path) root.reader.reread()
      // Unless there is something newer to write by now.
      if (code !== 0 || root.coming[place] === content) root.expect(place)
      if (code === 0) root.made(place)
      else root.failed()
      Qt.callLater(root.make)
    }
  }

  readonly property WatchedFile reader: WatchedFile { path: root.path }

  readonly property FileView writer: FileView {
    path: root.path
    preload: false
    printErrors: false
    atomicWrites: true
    blockWrites: true
    onSaveFailed: root.failed()
  }
}
