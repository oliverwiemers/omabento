import QtQuick
import qs.Commons
import qs.Ui
import "../../core/Search.js" as Search
import "../../ui"

Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false

  readonly property var snippets: service ? service.snippets : null
  property bool editing: false
  property string editedId: ""
  readonly property Item focusItem: editing ? nameField : list.focusItem
  readonly property string status: !editing && snippets && snippets.list.length > 0 ? hub.number(snippets.list.length) : ""

  function edit(snippet) {
    editedId = snippet ? snippet.id : ""
    nameField.text = snippet ? snippet.name : ""
    textBox.load(snippet ? snippet.text : "")
    editing = true
    Qt.callLater(hub.focusPage)
  }

  function save() {
    if (!snippets.save(editedId, nameField.text, textBox.text)) return
    back()
  }

  function back() {
    if (!editing) return false
    editing = false
    Qt.callLater(hub.focusPage)
    return true
  }

  function use(snippet) {
    var tool = snippets
    service.closeThen(function() { tool.paste(snippet) })
  }

  readonly property bool unfinished: editing
  onActiveChanged: if (!active) list.reset()

  readonly property Component headerActions: Component {
    PanelActionButton {
      visible: !root.editing
      iconText: "󰐕"
      tooltipText: root.hub.t("snippets.new") + " (Ctrl+N)"
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      onClicked: root.edit(null)
    }
  }

  spacing: Style.space(8)

  PlainLabel {
    hub: root.hub
    visible: !!root.snippets && root.snippets.broken
    width: parent.width
    wrapMode: Text.WordWrap
    color: root.hub.urgent
    font.pixelSize: Style.font.bodySmall
    text: visible ? root.hub.t("settings.broken").arg(root.service.shortPath(root.snippets.path)) : ""
  }

  SearchList {
    id: list
    visible: !root.editing
    width: parent.width
    hub: root.hub
    placeholder: root.hub.t("snippets.search")
    emptyText: root.hub.t("snippets.empty")
    rows: (root.snippets ? root.snippets.list : []).filter(function(entry) {
      return Search.matches(list.query, entry.name + " " + entry.text)
    }).map(function(entry) { return { key: entry.id, id: entry.id, name: entry.name, text: entry.text } })

    delegate: ListRow {
      searchList: list
      title: row ? row.name : ""
      subtitle: row ? row.text.replace(/\s+/g, " ").trim().slice(0, 200) : ""

      PanelActionButton {
        visible: parent.hasCursor && !parent.armed
        anchors.right: parent.right
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        iconText: "󰏫"
        tooltipText: root.hub.t("common.edit") + " (Ctrl+E)"
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.edit(parent.row)
      }
    }

    onActivated: function(row) { root.use(row) }
    onRemoveRequested: function(row) {
      arm(row, [{ id: "remove", text: root.hub.t("common.delete"), urgent: true }, { id: "cancel", text: root.hub.t("common.cancel") }])
    }
    onActionChosen: function(row, action) { if (action === "remove") root.snippets.remove(row.id) }
    onShortcut: function(event) {
      var row = rowsByKey[cursorKey]
      if (event.key === Qt.Key_N) root.edit(null)
      else if (event.key === Qt.Key_E && row) root.edit(row)
      else return
      event.accepted = true
    }
  }

  Column {
    visible: root.editing
    width: parent.width
    spacing: Style.space(8)

    function key(event) {
      if (!(event.modifiers & Qt.ControlModifier)) return
      if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_S) {
        root.save()
        event.accepted = true
      }
    }
    Keys.onPressed: function(event) { key(event) }

    TextField {
      id: nameField
      width: parent.width
      foreground: root.hub.fg
      font.family: root.hub.fontFamily
      placeholderText: root.hub.t("snippets.name")
      maximumLength: 120
      onAccepted: textBox.area.forceActiveFocus()
      KeyNavigation.tab: textBox.area
    }
    TextBox {
      id: textBox
      hub: root.hub
      width: parent.width
      height: Style.space(180)
      placeholderText: root.hub.t("snippets.text")
      area.Keys.priority: Keys.BeforeItem
      area.Keys.onPressed: function(event) { parent.key(event) }
    }
    PlainLabel {
      hub: root.hub
      dimmed: true
      width: parent.width
      wrapMode: Text.WordWrap
      font.pixelSize: Style.font.caption
      text: root.hub.t("snippets.placeholders").arg("{date} {time} {datetime} {clipboard} {date:yyyy-MM-dd}")
    }
    Row {
      anchors.right: parent.right
      spacing: Style.space(6)

      Button {
        text: root.hub.t("common.cancel")
        bordered: true
        focusable: true
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.back()
      }
      Button {
        text: root.hub.t("common.save")
        tooltipText: "Ctrl+S"
        enabled: textBox.text.trim() !== ""
        opacity: enabled ? 1 : 0.5
        bordered: true
        focusable: true
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.save()
      }
    }
  }
}
