import QtQuick
import qs.Commons
import qs.Ui
import "../../core/Files.js" as Files
import "../../ui"
import "Model.js" as Model

// One thing in the shelf's window: drag it out, or press it to open it.
CursorSurface {
  id: root

  required property var hub
  required property var shelf
  required property var item
  required property var dragSource
  readonly property var about: shelf.about[item.value] || null
  readonly property bool gone: shelf.missing(item)

  height: Style.space(46)
  foreground: hub.fg
  hasCursor: hover.hovered

  HoverHandler { id: hover }
  TapHandler { enabled: !root.gone; onDoubleTapped: root.shelf.open(root.item) }
  DragHandler {
    target: null
    enabled: !root.gone
    onActiveChanged: {
      if (!active) return
      var things = [root.item]
      var spot = centroid.pressPosition
      root.grabToImage(function(picture) { root.dragSource.start(things, picture, spot) })
    }
  }

  Item {
    id: mark
    anchors.left: parent.left
    anchors.leftMargin: Style.space(6)
    anchors.verticalCenter: parent.verticalCenter
    width: Style.space(34)
    height: width
    opacity: root.gone ? 0.55 : 1

    Image {
      id: preview
      anchors.fill: parent
      visible: status === Image.Ready
      source: root.item.kind === "file" && root.about && Files.hasPreview(root.item.value, root.about.size)
        ? Files.toUrl(root.item.value) : ""
      sourceSize { width: 96; height: 96 }
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      cache: false
    }
    PlainLabel {
      hub: root.hub
      visible: !preview.visible
      anchors.centerIn: parent
      text: Model.glyph(root.item, root.about)
      font.pixelSize: Style.font.display
    }
  }

  Column {
    anchors.left: mark.right
    anchors.leftMargin: Style.space(8)
    anchors.right: off.visible ? off.left : parent.right
    anchors.rightMargin: Style.space(6)
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(2)
    opacity: root.gone ? 0.55 : 1

    PlainLabel {
      hub: root.hub
      width: parent.width
      elide: root.item.kind === "file" ? Text.ElideMiddle : Text.ElideRight
      text: Model.title(root.item)
      font.pixelSize: Style.font.bodySmall
    }
    PlainLabel {
      hub: root.hub
      dimmed: true
      width: parent.width
      visible: text !== ""
      font.pixelSize: Style.font.caption
      text: root.gone ? root.hub.t("shelf.gone")
        : root.about && !root.about.directory ? root.hub.size(root.about.size)
        : root.item.kind === "file" ? root.hub.t("shelf.folder") : root.hub.t("shelf.kind." + root.item.kind)
    }
  }

  PanelActionButton {
    id: off
    visible: hover.hovered
    anchors.right: parent.right
    anchors.rightMargin: Style.space(4)
    anchors.verticalCenter: parent.verticalCenter
    iconText: "󰅖"
    tooltipText: root.hub.t("shelf.remove")
    foreground: root.hub.fg
    fontFamily: root.hub.fontFamily
    onClicked: root.shelf.remove([root.item.id])
  }
}
