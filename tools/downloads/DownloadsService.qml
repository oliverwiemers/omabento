import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import "../../core/Config.js" as Config
import "../../core/Files.js" as Files
import "Model.js" as Model

// Keeps an eye on the download folder: how many are on their way, for the
// bar, and which one has just arrived. The system says when the folder
// changes, so nothing here asks again and again.
Item {
  id: root

  required property var service

  readonly property bool notify: Config.downloadsNotify(service.config)
  function setNotify(on) { service.setValue("downloads", "notify", on) }

  property string folder: ""
  property var entries: []
  property bool loaded: false
  readonly property var running: Model.running(entries)

  Process {
    running: true
    command: ["xdg-user-dir", "DOWNLOAD"]
    stdout: StdioCollector {
      onStreamFinished: {
        var home = String(Quickshell.env("HOME")).replace(/\/+$/, "")
        var path = text.trim().replace(/\/+$/, "")
        // Without a folder of its own, xdg-user-dir names the whole home.
        root.folder = path === "" || path === home ? home + "/Downloads" : path
      }
    }
  }

  FolderListModel {
    id: listing
    folder: root.folder !== "" ? Files.toUrl(root.folder) : ""
    showDirs: true
    showDotAndDotDot: false
    showHidden: false
    // The newest first, as only so many are looked at.
    sortField: FolderListModel.Time
    onStatusChanged: soon.restart()
    onCountChanged: soon.restart()
    onDataChanged: soon.restart()
    onRowsInserted: soon.restart()
    onRowsRemoved: soon.restart()
    onModelReset: soon.restart()
    onLayoutChanged: soon.restart()
  }

  // A download that ends is renamed, removed and created within a moment.
  Timer { id: soon; interval: 300; onTriggered: root.read() }

  function read() {
    // Asked for a folder that isn't there, the model lists another one.
    if (folder === "" || listing.status !== FolderListModel.Ready || Files.fromUrl(listing.folder) !== folder) return
    var next = []
    for (var i = 0; i < Math.min(listing.count, Model.LOOKED_AT); i++) {
      var modified = listing.get(i, "fileModified")
      next.push({
        name: String(listing.get(i, "fileName")), size: Number(listing.get(i, "fileSize")) || 0,
        modified: modified ? modified.getTime() : 0, directory: listing.get(i, "fileIsDir") === true
      })
    }
    var before = entries
    var first = !loaded
    entries = next
    loaded = true
    if (first || !notify) return
    Model.finished(before, next).forEach(function(name) {
      service.notify("󰇚", service.t("downloads.done"), name, false)
    })
  }

  function open(path) { service.run(["xdg-open", path]) }
  function trash(path) {
    if (trasher.running) return
    trasher.command = ["gio", "trash", "--", path]
    trasher.running = true
  }

  Process {
    id: trasher
    onExited: function(code) {
      if (code !== 0) root.service.notify("󰇚", root.service.t("files.trashFailed"), "“" + Files.name(command[3]) + "”", false)
    }
  }
}
