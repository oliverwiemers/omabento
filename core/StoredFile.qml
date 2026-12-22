import QtQuick
import Quickshell.Io
import qs.Commons

// A small text file Omabento reads and writes. `text` follows changes made
// elsewhere, such as an editor or a dotfiles checkout, and is right as soon
// as write() returns. Writing makes the folder when it isn't there yet.
QtObject {
  id: root

  property string path: ""
  readonly property string text: reader.text

  signal failed()

  function write(content) {
    if (path === "") return
    writer.setText(content)
    reader.reread()
  }

  function reread() { reader.reread() }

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
