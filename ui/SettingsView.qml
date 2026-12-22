import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Ui
import "../core/Registry.js" as Registry

// Which tools are in the box. A tool's own options are on its page.
Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false
  readonly property string status: service && service.manifest ? service.manifest.version : ""

  property int cursor: 0

  function move(dx, dy) {
    cursor = Math.max(0, Math.min(Registry.TOOLS.length, cursor + dy))
    gate.reset()
    list.positionViewAtIndex(Math.min(cursor, Registry.TOOLS.length - 1), ListView.Contain)
  }
  function activate() {
    if (cursor < Registry.TOOLS.length) flip(Registry.TOOLS[cursor].id)
    else editConfig()
  }
  function flip(id) { service.setTool(id, !service.toolEnabled(id)) }
  function editConfig() {
    var path = service.configPath
    service.closeThen(function() { root.service.run(["omarchy-launch-editor", path]) })
  }

  spacing: Style.space(4)

  PointerMoveGate { id: gate; referenceItem: root }

  ListView {
    id: list
    width: parent.width
    // All of them don't fit on a laptop.
    height: Math.min(contentHeight, Style.space(560))
    clip: true
    spacing: Style.space(4)
    boundsBehavior: Flickable.StopAtBounds
    interactive: false
    model: Registry.TOOLS
    WheelScroll { flickable: list; gate: gate }
    ScrollBar.vertical: ScrollBar { policy: list.contentHeight > list.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }

    delegate: CursorSurface {
      id: row
      required property var modelData
      required property int index

      width: root.width
      height: Style.space(46)
      foreground: root.hub.fg
      hasCursor: root.cursor === index

      PlainLabel {
        id: glyph
        hub: root.hub
        anchors.left: parent.left
        anchors.leftMargin: Style.space(10)
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(24)
        text: row.modelData.glyph
        font.pixelSize: Style.font.iconLarge
      }
      Column {
        anchors.left: glyph.right
        anchors.leftMargin: Style.space(8)
        anchors.right: knob.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(2)

        PlainLabel { hub: root.hub; width: parent.width; text: root.hub.t("tool." + row.modelData.id + ".name") }
        PlainLabel {
          hub: root.hub
          dimmed: true
          width: parent.width
          text: root.hub.t("tool." + row.modelData.id + ".about")
          font.pixelSize: Style.font.caption
        }
      }
      ToggleSwitch {
        id: knob
        anchors.right: parent.right
        anchors.rightMargin: Style.space(10)
        anchors.verticalCenter: parent.verticalCenter
        interactive: false
        checked: !!root.service && root.service.toolEnabled(row.modelData.id)
        foreground: root.hub.fg
      }
      MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPositionChanged: function(mouse) { if (gate.moved(pointer, mouse)) root.cursor = row.index }
        onClicked: root.flip(row.modelData.id)
      }
    }
  }

  Item { width: 1; height: Style.space(4) }

  Button {
    text: root.hub.t("settings.edit")
    iconText: "󰏫"
    bordered: true
    foreground: root.hub.fg
    fontFamily: root.hub.fontFamily
    hasCursor: root.cursor === Registry.TOOLS.length
    onClicked: root.editConfig()
  }
}
