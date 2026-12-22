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
  readonly property var link: service ? service.commandLink : null

  // After the tools come the command and the button.
  function move(dx, dy) {
    cursor = Math.max(0, Math.min(Registry.TOOLS.length + 1, cursor + dy))
    gate.reset()
    list.positionViewAtIndex(Math.min(cursor, Registry.TOOLS.length - 1), ListView.Contain)
  }
  function activate() {
    if (cursor < Registry.TOOLS.length) flip(Registry.TOOLS[cursor].id)
    else if (cursor === Registry.TOOLS.length) flipCommand()
    else editConfig()
  }
  function flip(id) { service.setTool(id, !service.toolEnabled(id)) }
  function flipCommand() { if (link && link.state !== "taken") service.linkCommand(link.state === "linked" ? "unlink" : "link") }
  onActiveChanged: if (active && service) service.linkCommand("status")
  Component.onCompleted: if (active && service) service.linkCommand("status")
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
    height: Math.min(contentHeight, Style.space(520))
    clip: true
    spacing: Style.space(4)
    boundsBehavior: Flickable.StopAtBounds
    interactive: false
    model: Registry.TOOLS
    WheelScroll { flickable: list; gate: gate }
    ScrollBar.vertical: ScrollBar { policy: list.contentHeight > list.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }

    delegate: Choice {
      required property var modelData
      required property int index
      place: index
      glyph: modelData.glyph
      name: root.hub.t("tool." + modelData.id + ".name")
      about: root.hub.t("tool." + modelData.id + ".about")
      on: !!root.service && root.service.toolEnabled(modelData.id)
      onFlipped: root.flip(modelData.id)
    }
  }

  PanelSeparator { foreground: root.hub.fg }

  Choice {
    place: Registry.TOOLS.length
    glyph: "󰆍"
    name: root.hub.t("settings.command")
    about: !root.link ? "" : root.link.state === "taken" ? root.hub.t("settings.commandTaken").arg(root.service.shortPath(root.link.path))
      : root.link.found ? root.hub.t("settings.commandAbout") : root.hub.t("settings.commandLost").arg(root.service.shortPath(root.link.path))
    on: !!root.link && root.link.state === "linked"
    available: !!root.link && root.link.state !== "taken"
    onFlipped: root.flipCommand()
  }

  component Choice: CursorSurface {
    id: row
    property int place: 0
    property string glyph: ""
    property string name: ""
    property string about: ""
    property bool on: false
    property bool available: true
    signal flipped()

    width: root.width
    height: Style.space(46)
    foreground: root.hub.fg
    hasCursor: root.cursor === place

    PlainLabel {
      id: mark
      hub: root.hub
      anchors.left: parent.left
      anchors.leftMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(24)
      text: row.glyph
      font.pixelSize: Style.font.iconLarge
    }
    Column {
      anchors.left: mark.right
      anchors.leftMargin: Style.space(8)
      anchors.right: knob.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(2)

      PlainLabel { hub: root.hub; width: parent.width; text: row.name }
      PlainLabel {
        hub: root.hub
        dimmed: true
        width: parent.width
        text: row.about
        font.pixelSize: Style.font.caption
      }
    }
    ToggleSwitch {
      id: knob
      visible: row.available
      anchors.right: parent.right
      anchors.rightMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      interactive: false
      checked: row.on
      foreground: root.hub.fg
    }
    MouseArea {
      id: pointer
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onPositionChanged: function(mouse) { if (gate.moved(pointer, mouse)) root.cursor = row.place }
      onClicked: row.flipped()
    }
  }

  Item { width: 1; height: Style.space(4) }

  Button {
    text: root.hub.t("settings.edit")
    iconText: "󰏫"
    bordered: true
    foreground: root.hub.fg
    fontFamily: root.hub.fontFamily
    hasCursor: root.cursor === Registry.TOOLS.length + 1
    onClicked: root.editConfig()
  }
}
