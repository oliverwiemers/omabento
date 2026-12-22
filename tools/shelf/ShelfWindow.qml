import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../../ui"
import "Model.js" as Model

// The shelf as a small window at the edge of the screen. It never takes the
// keyboard, and stays while windows and workspaces change under it.
PanelWindow {
  id: root

  required property var service
  required property var shelf
  readonly property bool dragging: look.dragging
  onDraggingChanged: shelf.dragging = dragging
  Component.onDestruction: shelf.dragging = false
  readonly property int count: shelf.items.length
  readonly property bool mirrored: Commons.I18n.rightToLeft

  screen: {
    var screens = Quickshell.screens
    for (var i = 0; i < screens.length; i++) if (screens[i].name === shelf.screenName) return screens[i]
    return null
  }
  anchors { right: !root.mirrored; left: root.mirrored }
  margins { right: Style.gapsOut; left: Style.gapsOut }
  exclusionMode: ExclusionMode.Normal
  exclusiveZone: 0
  implicitWidth: Style.space(260)
  implicitHeight: card.height
  color: "transparent"
  WlrLayershell.namespace: "omabento-shelf"
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

  // Brought up by a drag that then went elsewhere, or just emptied: it goes
  // again by itself.
  Timer {
    interval: 2500
    running: root.shelf.shown && !root.shelf.pinned && root.count === 0 && !dropArea.containsDrag && !hover.hovered
    onTriggered: root.shelf.hide()
  }

  BorderSurface {
    id: card
    width: parent.width
    height: look.height + Style.space(20)
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Math.max(1, Style.space(2)))
    radius: Style.cornerRadius

    property bool settled: false
    Component.onCompleted: settled = true
    opacity: settled && root.shelf.shown ? 1 : 0
    onOpacityChanged: root.shelf.fading = opacity > 0
    scale: settled && root.shelf.shown ? 1 : 0.97
    transformOrigin: root.mirrored ? Item.Left : Item.Right
    Behavior on opacity { NumberAnimation { duration: Style.duration(root.shelf.shown ? 180 : 120); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Style.duration(root.shelf.shown ? 180 : 120); easing.type: Easing.OutCubic } }

    HoverHandler { id: hover }

    DropArea {
      id: dropArea
      anchors.fill: parent
      onEntered: function(drag) { drag.accepted = !root.dragging }
      onDropped: function(drop) { if (!root.dragging && root.shelf.drop(drop)) drop.accept(Qt.CopyAction) }
    }

    Look {
      id: look
      service: root.service
      x: Style.space(10)
      y: Style.space(10)
      width: parent.width - Style.space(20)
      height: column.implicitHeight

      LayoutMirroring.enabled: root.mirrored
      LayoutMirroring.childrenInherit: true

      DragSource {
        id: source
        hub: look
        onFinished: function(items, taken) { root.shelf.carried(items, taken) }
      }

      Column {
        id: column
        width: parent.width
        spacing: Style.space(6)

        Item {
          width: parent.width
          implicitHeight: buttons.implicitHeight

          PlainLabel {
            hub: look
            anchors.left: parent.left
            anchors.leftMargin: Style.space(4)
            anchors.right: buttons.left
            anchors.verticalCenter: parent.verticalCenter
            text: "󱊔  " + look.t("tool.shelf.name")
            font.bold: true
          }
          Row {
            id: buttons
            anchors.right: parent.right
            spacing: Style.space(2)

            PanelActionButton {
              visible: root.count > 0
              iconText: "󰃢"
              tooltipText: look.t("shelf.clear")
              foreground: look.fg
              fontFamily: look.fontFamily
              onClicked: root.shelf.clear()
            }
            PanelActionButton {
              iconText: "󰅖"
              tooltipText: look.t("common.close")
              foreground: look.fg
              fontFamily: look.fontFamily
              onClicked: root.shelf.hide()
            }
          }
        }

        ListView {
          id: list
          width: parent.width
          height: Math.min(contentHeight, Style.space(420))
          visible: count > 0
          clip: true
          spacing: Style.space(2)
          interactive: false
          boundsBehavior: Flickable.StopAtBounds
          model: root.shelf.items
          delegate: ShelfTile {
            required property var modelData
            width: list.width
            hub: look
            shelf: root.shelf
            item: modelData
            dragSource: source
          }
          WheelScroll { flickable: list }
        }

        // Where a drop goes; while something hovers here, also with items.
        Rectangle {
          visible: root.count === 0 || dropArea.containsDrag
          width: parent.width
          height: Style.space(root.count === 0 ? 90 : 44)
          radius: Style.cornerRadius
          color: dropArea.containsDrag ? Qt.alpha(look.accent, 0.15) : "transparent"
          border.width: 1
          border.color: dropArea.containsDrag ? look.accent : Qt.alpha(look.fg, 0.25)

          PlainLabel {
            hub: look
            dimmed: !dropArea.containsDrag
            anchors.centerIn: parent
            width: parent.width - Style.space(20)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            font.pixelSize: Style.font.bodySmall
            text: look.t("shelf.drop")
          }
        }

        CursorSurface {
          id: all
          readonly property var things: root.shelf.present
          visible: things.length > 1 && !dropArea.containsDrag
          width: parent.width
          height: Style.space(32)
          bordered: true
          foreground: look.fg
          hasCursor: allHover.hovered

          HoverHandler { id: allHover; cursorShape: Qt.OpenHandCursor }
          DragHandler {
            target: null
            onActiveChanged: {
              if (!active) return
              var things = all.things
              var spot = centroid.pressPosition
              all.grabToImage(function(picture) { source.start(things, picture, spot) })
            }
          }
          PlainLabel {
            hub: look
            anchors.centerIn: parent
            text: "󰇛  " + look.tn("shelf.takeAll", all.things.length).arg(look.number(all.things.length))
            font.pixelSize: Style.font.bodySmall
          }
        }
      }
    }
  }
}
