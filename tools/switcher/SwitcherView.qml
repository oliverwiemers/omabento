import QtQuick
import qs.Commons
import qs.Ui
import "../../core"
import "../../core/Search.js" as Search
import "../../ui"

// The same windows as a list to search, for when there are many.
Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false
  readonly property var switcher: service ? service.switcher : null
  readonly property Item focusItem: list.focusItem
  readonly property string status: reader.list.length > 0 ? hub.number(reader.list.length) : ""

  onActiveChanged: if (active) reader.read(); else list.reset()
  Component.onCompleted: if (active) reader.read()

  WindowList { id: reader }
  Timer { id: later; interval: 400; onTriggered: reader.read() }

  spacing: Style.space(8)

  SearchList {
    id: list
    width: parent.width
    hub: root.hub
    placeholder: root.hub.t("switcher.search")
    emptyText: root.hub.t("switcher.empty")
    maximumHeight: Style.space(330)
    rows: reader.list.filter(function(entry) {
      return Search.matches(list.query, entry.title + " " + root.service.programName(entry.appId) + " " + entry.appId)
    })

    delegate: ListRow {
      searchList: list
      glyph: !row ? "" : row.minimized ? "󰖰" : "󰖲"
      title: row ? row.title || root.service.programName(row.appId) : ""
      subtitle: row ? root.service.programName(row.appId) : ""
      trailing: !row ? "" : row.minimized ? root.hub.t("switcher.minimized") : row.place !== "" ? root.hub.t("switcher.workspace").arg(row.place) : ""
    }

    onActivated: function(row) {
      var switcher = root.switcher
      root.service.closeThen(function() { switcher.activate(row) })
    }
    onRemoveRequested: function(row) {
      arm(row, [{ id: "close", text: root.hub.t("switcher.close"), urgent: true }, { id: "cancel", text: root.hub.t("common.cancel") }])
    }
    onActionChosen: function(row, action) {
      if (action !== "close") return
      root.switcher.closeWindow(row)
      later.restart()
    }
  }

  PanelSeparator { foreground: root.hub.fg }
  SwitchRow {
    hub: root.hub
    title: root.hub.t("switcher.onlyHere")
    about: root.hub.t("switcher.onlyHereAbout")
    checked: !!root.switcher && root.switcher.onlyHere
    onToggled: root.service.setValue("switcher", "workspace", !root.switcher.onlyHere)
  }
  KeyRow { hub: root.hub; action: "switcher" }
}
