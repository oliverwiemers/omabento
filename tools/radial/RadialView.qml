import QtQuick
import qs.Commons
import qs.Ui
import "../../core/Actions.js" as Actions
import "../../core/Search.js" as Search
import "../../ui"
import "Model.js" as Model

// What is in the ring, in its order: clockwise from the top.
Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false
  readonly property var radial: service ? service.radial : null
  readonly property var ids: radial ? radial.ids : []

  property bool adding: false
  property int cursor: 0
  property bool cursorShown: false

  readonly property Item focusItem: adding ? choices.focusItem : null
  readonly property string status: ids.length > 0 ? hub.t("radial.places").arg(hub.number(ids.length)).arg(hub.number(Model.MOST)) : ""

  onActiveChanged: if (!active) { adding = false; cursor = 0; cursorShown = false }
  onIdsChanged: cursor = Math.max(0, Math.min(cursor, ids.length - 1))

  function setAdding(on) {
    adding = on
    if (on) choices.reset()
    Qt.callLater(hub.focusPage)
  }
  function back() {
    if (!adding) return false
    setAdding(false)
    return true
  }

  function move(dx, dy) {
    if (cursorShown) cursor = Math.max(0, Math.min(ids.length - 1, cursor + dy))
    cursorShown = true
  }
  function remove() { if (cursorShown && ids.length > 0) radial.save(Model.without(ids, cursor)) }
  function shift(index, delta) {
    var next = Model.moved(ids, index, delta)
    if (next && radial.save(next)) cursor = index + delta
  }
  function textKey(text) {
    if (text === "n") setAdding(true)
    else if (cursorShown && (text === "+" || text === "K")) shift(cursor, -1)
    else if (cursorShown && (text === "-" || text === "J")) shift(cursor, 1)
  }

  readonly property Component headerActions: Component {
    Row {
      visible: !root.adding
      spacing: Style.space(2)

      PanelActionButton {
        iconText: "󰐊"
        tooltipText: root.hub.t("radial.try")
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.radial.toggle(false)
      }
      PanelActionButton {
        enabled: root.ids.length < Model.MOST
        opacity: enabled ? 1 : 0.3
        iconText: "󰐕"
        tooltipText: root.hub.t("radial.add") + " (N)"
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.setAdding(true)
      }
    }
  }

  spacing: Style.space(6)

  PointerMoveGate { id: gate; referenceItem: root }

  PlainLabel {
    hub: root.hub
    dimmed: true
    visible: !root.adding && root.ids.length === 0
    width: parent.width
    horizontalAlignment: Text.AlignHCenter
    text: root.hub.t("radial.empty")
  }

  Repeater {
    model: root.adding ? [] : root.ids

    CursorSurface {
      id: row
      required property string modelData
      required property int index
      readonly property var found: Actions.find(modelData)

      width: root.width
      height: Style.space(36)
      foreground: root.hub.fg
      hasCursor: root.cursorShown && root.cursor === index

      MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        onPositionChanged: function(mouse) {
          if (!gate.moved(pointer, mouse)) return
          root.cursor = row.index
          root.cursorShown = true
        }
      }
      PlainLabel {
        id: mark
        hub: root.hub
        x: Style.space(10)
        width: Style.space(24)
        anchors.verticalCenter: parent.verticalCenter
        text: row.found ? row.found.glyph : "󰋗"
        font.pixelSize: Style.font.iconLarge
      }
      PlainLabel {
        hub: root.hub
        dimmed: root.service.action(row.modelData) === null
        anchors.left: mark.right
        anchors.leftMargin: Style.space(8)
        anchors.right: buttons.left
        anchors.verticalCenter: parent.verticalCenter
        text: root.service.actionName(row.modelData)
      }
      Row {
        id: buttons
        visible: row.hasCursor
        anchors.right: parent.right
        anchors.rightMargin: Style.space(4)
        anchors.verticalCenter: parent.verticalCenter

        PanelActionButton {
          enabled: row.index > 0
          opacity: enabled ? 1 : 0.3
          iconText: "󰅃"
          tooltipText: root.hub.t("audio.up") + " (+)"
          foreground: root.hub.fg
          fontFamily: root.hub.fontFamily
          onClicked: root.shift(row.index, -1)
        }
        PanelActionButton {
          enabled: row.index < root.ids.length - 1
          opacity: enabled ? 1 : 0.3
          iconText: "󰅀"
          tooltipText: root.hub.t("audio.down") + " (-)"
          foreground: root.hub.fg
          fontFamily: root.hub.fontFamily
          onClicked: root.shift(row.index, 1)
        }
        PanelActionButton {
          iconText: "󰅖"
          tooltipText: root.hub.t("radial.remove")
          foreground: root.hub.fg
          fontFamily: root.hub.fontFamily
          onClicked: root.radial.save(Model.without(root.ids, row.index))
        }
      }
    }
  }

  SearchList {
    id: choices
    visible: root.adding
    width: parent.width
    hub: root.hub
    placeholder: root.hub.t("keys.searchActions")
    rows: !root.service || !root.adding ? [] : Actions.choices(root.service.toolEnabled).filter(function(action) {
      return action.id !== "radial" && root.ids.indexOf(action.id) < 0
    }).map(function(action) {
      return { key: action.id, glyph: action.glyph, name: (action.page ? root.hub.t("keys.page") : "%1").arg(root.hub.t(action.key)) }
    }).filter(function(row) { return Search.matches(choices.query, row.name) })

    delegate: ListRow {
      searchList: choices
      glyph: row ? row.glyph : ""
      title: row ? row.name : ""
    }
    onActivated: function(row) {
      root.radial.save(Model.withItem(root.ids, row.key))
      root.setAdding(false)
    }
  }

  PanelSeparator { visible: !root.adding; foreground: root.hub.fg }
  KeyRow { visible: !root.adding; hub: root.hub; action: "radial" }
}
