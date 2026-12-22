import QtQuick
import qs.Commons
import qs.Ui
import "../../core"
import "../../core/Search.js" as Search
import "../../core/Windows.js" as Windows
import "../../ui"

// Which programs think twice, and how.
Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false
  readonly property var guard: service ? service.guard : null
  readonly property Item focusItem: list.visible ? list.focusItem : null
  readonly property string status: guard && guard.guarding && !guard.all ? hub.number(guard.apps.length) : ""

  onActiveChanged: if (active) reader.read(); else list.reset()
  Component.onCompleted: if (active) reader.read()

  WindowList { id: reader }

  spacing: Style.space(10)

  PlainLabel {
    hub: root.hub
    dimmed: true
    width: parent.width
    wrapMode: Text.WordWrap
    font.pixelSize: Style.font.bodySmall
    text: root.hub.t("guard.about")
  }
  ButtonGroup {
    options: [{ value: "twice", label: root.hub.t("guard.mode.twice") }, { value: "hold", label: root.hub.t("guard.mode.hold") }]
    value: root.guard ? root.guard.mode : ""
    foreground: root.hub.fg
    fontFamily: root.hub.fontFamily
    fontSize: Style.font.bodySmall
    onChanged: function(value) { root.service.setValue("guard", "mode", value) }
  }
  SwitchRow {
    hub: root.hub
    title: root.hub.t("guard.all")
    checked: !!root.guard && root.guard.all
    onToggled: root.service.setValue("guard", "all", !root.guard.all)
  }

  SearchList {
    id: list
    visible: !!root.guard && !root.guard.all
    onVisibleChanged: Qt.callLater(root.hub.focusPage)
    width: parent.width
    hub: root.hub
    placeholder: root.hub.t("guard.search")
    emptyText: root.hub.t("guard.empty")
    maximumHeight: Style.space(300)
    rows: Windows.appIds(reader.list, root.guard ? root.guard.apps : []).map(function(appId) {
      return { key: appId, appId: appId, name: root.service.programName(appId), on: !!root.guard && root.guard.apps.indexOf(appId) >= 0 }
    }).filter(function(row) { return Search.matches(list.query, row.name + " " + row.appId) })
      .sort(function(a, b) { return a.name.localeCompare(b.name) })

    delegate: ListRow {
      searchList: list
      glyph: row && row.on ? "󰄵" : "󰄱"
      title: row ? row.name : ""
      trailingSubtitle: row && row.name !== row.appId ? row.appId : ""
    }
    onActivated: function(row) { root.guard.setApp(row.appId, !row.on) }
  }
  PlainLabel {
    hub: root.hub
    dimmed: true
    visible: list.visible
    width: parent.width
    wrapMode: Text.WordWrap
    font.pixelSize: Style.font.caption
    text: root.hub.t("guard.openToAdd")
  }
}
