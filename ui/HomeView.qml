import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../core/Registry.js" as Registry
import "../core/Grid.js" as Grid

// The box: a compartment per tool, and Omarchy's own tools underneath.
Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false

  readonly property var tools: service ? service.enabledTools : []
  readonly property var sections: [{ count: tools.length, columns: 3 }, { count: Registry.SHORTCUTS.length, columns: 4 }]
  // So many that they move closer together.
  readonly property bool full: tools.length > 18
  property int cursor: 0
  // The cursor shows once the keyboard or the pointer has moved it.
  property bool cursorShown: false

  onActiveChanged: if (!active) { cursor = 0; cursorShown = false }
  onToolsChanged: cursor = Math.min(cursor, Math.max(0, Grid.total(sections) - 1))

  // A page that opens under a resting pointer hasn't been pointed at.
  PointerMoveGate { id: gate; referenceItem: root }
  function point(area, mouse, index) {
    if (!gate.moved(area, mouse)) return
    cursor = index
    cursorShown = true
  }

  function move(dx, dy) {
    if (cursorShown) cursor = Math.max(0, Grid.move(cursor, dx, dy, sections))
    cursorShown = true
  }

  function activate() {
    if (cursorShown) run(cursor)
    else cursorShown = true
  }

  function run(index) {
    if (index < tools.length) {
      hub.show(tools[index].id)
      return
    }
    var shortcut = Registry.SHORTCUTS[index - tools.length]
    if (shortcut) service.closeThen(function() { root.service.run(shortcut.command) })
  }

  function textKey(text) {
    var digit = parseInt(text)
    if (digit >= 1 && digit <= tools.length) run(digit - 1)
    else if (text === "," || text === "s") hub.show("settings")
  }

  function toolStatus(id) {
    if (!service) return ""
    if (id === "timer" && service.timer && service.timer.active) return service.timer.readout
    if (id === "shelf" && service.shelf && service.shelf.items.length > 0)
      return hub.tn("shelf.count", service.shelf.items.length).arg(hub.number(service.shelf.items.length))
    if (id === "downloads" && service.downloads && service.downloads.running.length > 0)
      return hub.tn("downloads.running", service.downloads.running.length).arg(hub.number(service.downloads.running.length))
    if ((id === "cleanup" && service.cleaning) || (id === "uninstall" && service.uninstalling)) return hub.t(id + ".working")
    if (id === "links" && service.links && service.links.auto) return hub.t("links.autoShort")
    return ""
  }

  spacing: Style.space(12)

  Grid {
    id: toolGrid
    visible: root.tools.length > 0
    width: parent.width
    columns: 3
    spacing: Style.space(8)

    Repeater {
      model: root.tools

      CursorSurface {
        id: tile
        required property var modelData
        required property int index
        readonly property string status: root.toolStatus(modelData.id)

        width: Math.floor((toolGrid.width - toolGrid.spacing * 2) / 3)
        height: Style.space(root.full ? 56 : root.tools.length > 12 ? 62 : 76)
        bordered: true
        foreground: root.hub.fg
        hasCursor: root.cursorShown && root.cursor === index

        Column {
          anchors.centerIn: parent
          width: parent.width - Style.space(12)
          spacing: Style.space(root.full ? 1 : 5)

          PlainLabel {
            hub: root.hub
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: tile.modelData.glyph
            font.pixelSize: Style.font.display
            color: tile.status !== "" ? root.hub.accent : root.hub.fg
          }
          PlainLabel {
            hub: root.hub
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: tile.status !== "" ? tile.status : root.hub.t("tool." + tile.modelData.id + ".name")
            color: tile.status !== "" ? root.hub.accent : root.hub.fg
          }
        }

        MouseArea {
          id: tileMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onPositionChanged: function(mouse) { root.point(tileMouse, mouse, tile.index) }
          onClicked: root.run(tile.index)
        }
        PanelToolTip {
          visible: tileMouse.containsMouse
          text: root.hub.t("tool." + tile.modelData.id + ".about")
          fontFamily: root.hub.fontFamily
        }
      }
    }
  }

  PlainLabel {
    hub: root.hub
    visible: root.tools.length === 0
    dimmed: true
    width: parent.width
    wrapMode: Text.WordWrap
    text: root.hub.t("home.empty")
  }

  PanelSectionHeader {
    text: root.hub.t("home.omarchy")
    foreground: root.hub.fg
    fontFamily: root.hub.fontFamily
  }

  Grid {
    id: shortcutGrid
    width: parent.width
    columns: 4
    spacing: Style.space(6)

    Repeater {
      model: Registry.SHORTCUTS

      CursorSurface {
        id: shortcut
        required property var modelData
        required property int index
        readonly property int position: root.tools.length + index

        width: Math.floor((shortcutGrid.width - shortcutGrid.spacing * 3) / 4)
        height: Style.space(52)
        foreground: root.hub.fg
        hasCursor: root.cursorShown && root.cursor === position

        Column {
          anchors.centerIn: parent
          width: parent.width - Style.space(6)
          spacing: Style.space(4)

          PlainLabel {
            hub: root.hub
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: shortcut.modelData.glyph
            font.pixelSize: Style.font.iconLarge
          }
          PlainLabel {
            hub: root.hub
            dimmed: true
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.hub.t("shortcut." + shortcut.modelData.id)
            font.pixelSize: Style.font.caption
          }
        }

        MouseArea {
          id: shortcutMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onPositionChanged: function(mouse) { root.point(shortcutMouse, mouse, shortcut.position) }
          onClicked: root.run(shortcut.position)
        }
      }
    }
  }
}
