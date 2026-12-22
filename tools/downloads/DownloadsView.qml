import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui
import "../../core/Files.js" as Files
import "../../core/Search.js" as Search
import "../../ui"
import "Model.js" as Model

Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false

  readonly property var downloads: service ? service.downloads : null
  readonly property Item focusItem: list.focusItem
  readonly property int running: downloads ? downloads.running.length : 0
  readonly property string status: running > 0 ? hub.tn("downloads.running", running).arg(hub.number(running)) : ""
  property var sizes: ({})
  property date now: new Date()

  onActiveChanged: if (active) now = new Date(); else list.reset()

  readonly property Component headerActions: Component {
    PanelActionButton {
      iconText: "󰉋"
      tooltipText: root.hub.t("downloads.openFolder")
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      onClicked: root.service.closeThen(function() { root.downloads.open(root.downloads.folder) })
    }
  }

  // The folder doesn't change while a file in it grows.
  Timer {
    interval: 1000
    repeat: true
    triggeredOnStart: true
    running: root.active && root.running > 0
    onTriggered: {
      root.now = new Date()
      if (sizer.running) return
      sizer.command = ["stat", "-c", "%s %n", "--"].concat(root.downloads.running.map(function(entry) { return root.downloads.folder + "/" + entry.name }))
      sizer.running = true
    }
  }
  Process {
    id: sizer
    stdout: StdioCollector { onStreamFinished: root.sizes = Model.parseSizes(text) }
  }

  spacing: Style.space(10)

  SearchList {
    id: list
    width: parent.width
    hub: root.hub
    placeholder: root.hub.t("downloads.search")
    emptyText: root.downloads && root.downloads.loaded ? root.hub.t("downloads.empty").arg(root.service.shortPath(root.downloads.folder)) : root.hub.t("common.loading")
    rows: (root.downloads ? Model.rows(root.downloads.entries, root.downloads.folder, root.sizes) : []).filter(function(row) {
      return Search.matches(list.query, row.name)
    })

    delegate: ListRow {
      searchList: list
      glyph: !row ? "" : row.running ? "󰇚" : Files.glyph(row.name, row.directory)
      title: row ? row.title : ""
      subtitle: !row ? "" : row.running ? root.hub.t("downloads.onItsWay") : root.hub.ago(row.modified, root.now.getTime())
      trailing: row && !row.directory ? root.hub.size(row.size) : ""
      carries: row && !row.running ? [{ kind: "file", value: row.path }] : []
    }

    onActivated: function(row) {
      var actions = [{ id: "reveal", text: root.hub.t("files.reveal") }]
      if (!row.running) {
        actions.unshift({ id: "open", text: root.hub.t("files.open") })
        if (root.service.shelf) actions.push({ id: "shelve", text: root.hub.t("files.shelve") })
        actions.push({ id: "trash", text: root.hub.t("files.trash"), urgent: true })
      }
      arm(row, actions)
    }
    onRemoveRequested: function(row) {
      if (!row.running) arm(row, [{ id: "trash", text: root.hub.t("files.trash"), urgent: true }])
    }
    onActionChosen: function(row, action) {
      if (action === "trash") root.downloads.trash(row.path)
      else if (action === "shelve") root.service.shelf.put([{ kind: "file", value: row.path }])
      else root.service.closeThen(function() {
        if (action === "open") root.downloads.open(row.path)
        else root.service.reveal(row.path)
      })
    }
  }

  PanelSeparator { foreground: root.hub.fg }

  SwitchRow {
    hub: root.hub
    title: root.hub.t("downloads.notify")
    about: root.hub.t("downloads.notifyAbout")
    checked: !!root.downloads && root.downloads.notify
    onToggled: root.downloads.setNotify(!root.downloads.notify)
  }
}
