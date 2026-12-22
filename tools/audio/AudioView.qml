import QtQuick
import qs.Commons
import qs.Ui
import "../../ui"

// Speakers above microphones, each in the order they are preferred. Ctrl and
// the arrows move a row, and so do the arrows on it.
Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false

  readonly property var audio: service ? service.audio : null
  readonly property var outputs: audio ? audio.rows("outputs") : []
  readonly property var inputs: audio ? audio.rows("inputs") : []
  readonly property int total: outputs.length + inputs.length

  property int cursor: 0
  property bool cursorShown: false

  Binding { target: root.audio; property: "watched"; value: root.active; when: !!root.audio }
  onActiveChanged: if (!active) { cursor = 0; cursorShown = false }
  onTotalChanged: cursor = Math.max(0, Math.min(cursor, total - 1))

  function at(index) {
    return index < outputs.length ? { kind: "outputs", row: outputs[index] }
      : index < total ? { kind: "inputs", row: inputs[index - outputs.length] } : null
  }

  function move(dx, dy) {
    if (cursorShown) cursor = Math.max(0, Math.min(total - 1, cursor + dy))
    cursorShown = true
  }
  function activate() {
    var spot = at(cursor)
    if (cursorShown && spot && spot.row.present) audio.use(spot.kind, spot.row)
    cursorShown = true
  }
  function remove() {
    var spot = at(cursor)
    if (cursorShown && spot && !spot.row.present) audio.forget(spot.kind, spot.row.name)
  }
  function shift(index, delta) {
    var spot = at(index)
    if (spot && audio.move(spot.kind, spot.row.name, delta)) cursor = index + delta
  }
  function textKey(text) {
    if (!cursorShown) return
    if (text === "+" || text === "K") shift(cursor, -1)
    else if (text === "-" || text === "J") shift(cursor, 1)
  }

  spacing: Style.space(6)

  PointerMoveGate { id: gate; referenceItem: root }

  component Device: CursorSurface {
    id: device
    required property var modelData
    required property int index
    property string kind: ""
    property int offset: 0
    property int count: 0
    readonly property int position: offset + index
    readonly property bool current: !!root.audio && modelData.present
      && modelData.name === (kind === "outputs" ? root.audio.currentOutput : root.audio.currentInput)

    width: root.width
    height: Style.space(38)
    foreground: root.hub.fg
    hasCursor: root.cursorShown && root.cursor === position

    MouseArea {
      id: pointer
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: device.modelData.present ? Qt.PointingHandCursor : Qt.ArrowCursor
      onPositionChanged: function(mouse) {
        if (!gate.moved(pointer, mouse)) return
        root.cursor = device.position
        root.cursorShown = true
      }
      onClicked: if (device.modelData.present) root.audio.use(device.kind, device.modelData)
    }

    PlainLabel {
      id: place
      hub: root.hub
      dimmed: true
      x: Style.space(10)
      width: Style.space(18)
      anchors.verticalCenter: parent.verticalCenter
      text: root.hub.number(device.index + 1)
      font.pixelSize: Style.font.bodySmall
    }
    PlainLabel {
      id: name
      hub: root.hub
      dimmed: !device.modelData.present
      anchors.left: place.right
      anchors.leftMargin: Style.space(6)
      anchors.right: arrows.visible ? arrows.left : note.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      color: device.current ? root.hub.accent : dimmed ? root.hub.dim : root.hub.fg
      text: (device.modelData.glyph !== "" ? device.modelData.glyph + "  " : "") + device.modelData.label
    }
    PlainLabel {
      id: note
      hub: root.hub
      dimmed: true
      visible: !arrows.visible
      anchors.right: parent.right
      anchors.rightMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      font.pixelSize: Style.font.caption
      text: device.current ? root.hub.t("audio.current") : device.modelData.present ? "" : root.hub.t("audio.absent")
    }
    Row {
      id: arrows
      visible: device.hasCursor
      anchors.right: parent.right
      anchors.rightMargin: Style.space(4)
      anchors.verticalCenter: parent.verticalCenter

      PanelActionButton {
        visible: !device.modelData.present
        iconText: "󰅖"
        tooltipText: root.hub.t("audio.forget")
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.audio.forget(device.kind, device.modelData.name)
      }
      PanelActionButton {
        enabled: device.index > 0
        opacity: enabled ? 1 : 0.3
        iconText: "󰅃"
        tooltipText: root.hub.t("audio.up") + " (+)"
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.shift(device.position, -1)
      }
      PanelActionButton {
        enabled: device.index < device.count - 1
        opacity: enabled ? 1 : 0.3
        iconText: "󰅀"
        tooltipText: root.hub.t("audio.down") + " (-)"
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.shift(device.position, 1)
      }
    }
  }

  PanelSectionHeader { text: root.hub.t("audio.outputs"); foreground: root.hub.fg; fontFamily: root.hub.fontFamily }
  Repeater {
    model: root.outputs
    Device { kind: "outputs"; count: root.outputs.length }
  }
  PanelSectionHeader { text: root.hub.t("audio.inputs"); foreground: root.hub.fg; fontFamily: root.hub.fontFamily }
  Repeater {
    model: root.inputs
    Device { kind: "inputs"; offset: root.outputs.length; count: root.inputs.length }
  }

  PanelSeparator { foreground: root.hub.fg }

  SwitchRow {
    hub: root.hub
    title: root.hub.t("audio.auto")
    about: root.hub.t("audio.autoAbout")
    checked: !!root.audio && root.audio.auto
    onToggled: root.audio.setAuto(!root.audio.auto)
  }
}
