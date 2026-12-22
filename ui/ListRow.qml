import QtQuick
import qs.Commons
import qs.Ui

// A row of a SearchList: two lines, something at the end, and the actions
// underneath while the row is armed.
CursorSurface {
  id: root

  required property string rowKey
  required property int index
  required property var searchList
  readonly property var hub: searchList.hub
  readonly property var row: searchList.rowsByKey[rowKey] || null
  readonly property bool armed: searchList.armedKey === rowKey

  property string title: ""
  property string subtitle: ""
  property string trailing: ""
  property string trailingSubtitle: ""
  property string glyph: ""
  property bool faded: false
  // Shelf items to drag out of the list with this row.
  property var carries: []

  width: ListView.view ? ListView.view.width : 0
  height: line.height + (armed ? buttons.height + Style.space(8) : 0)
  foreground: hub.fg
  hasCursor: searchList.cursorKey === rowKey

  MouseArea {
    id: pointer
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onPositionChanged: function(mouse) { root.searchList.pointed(pointer, mouse, root.rowKey) }
    // A click on an armed row's own line puts it down again; its buttons
    // do the deed.
    onClicked: if (root.armed) root.searchList.disarm(); else root.searchList.press(root.row)
  }

  DragHandler {
    id: puller
    target: null
    enabled: root.carries.length > 0
    onActiveChanged: {
      if (!active) return
      var things = root.carries
      var spot = centroid.pressPosition
      root.searchList.disarm()
      root.grabToImage(function(picture) { root.searchList.dragSource.start(things, picture, spot) })
    }
  }

  Item {
    id: line
    opacity: root.faded ? 0.55 : 1
    width: parent.width
    height: Style.space(root.subtitle !== "" ? 44 : 32)

    PlainLabel {
      id: mark
      hub: root.hub
      visible: root.glyph !== ""
      width: visible ? Style.space(24) : 0
      anchors.left: parent.left
      anchors.leftMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      text: root.glyph
      font.pixelSize: Style.font.iconLarge
    }

    Column {
      anchors.left: mark.right
      anchors.leftMargin: mark.visible ? Style.space(8) : 0
      anchors.right: ends.left
      anchors.rightMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(2)

      PlainLabel { hub: root.hub; width: parent.width; text: root.title }
      PlainLabel {
        hub: root.hub
        visible: root.subtitle !== ""
        dimmed: true
        width: parent.width
        text: root.subtitle
        font.pixelSize: Style.font.caption
      }
    }
    Column {
      id: ends
      anchors.right: parent.right
      anchors.rightMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(2)

      PlainLabel { hub: root.hub; anchors.right: parent.right; visible: text !== ""; text: root.trailing }
      PlainLabel {
        hub: root.hub
        visible: text !== ""
        dimmed: true
        anchors.right: parent.right
        text: root.trailingSubtitle
        font.pixelSize: Style.font.caption
      }
    }
  }

  Row {
    id: buttons
    visible: root.armed
    anchors.top: line.bottom
    anchors.right: parent.right
    anchors.rightMargin: Style.space(8)
    spacing: Style.space(6)

    Repeater {
      model: root.armed ? root.searchList.armedActions : []

      Button {
        required property var modelData
        required property int index
        text: modelData.text
        bordered: true
        fontSize: Style.font.bodySmall
        fontFamily: root.hub.fontFamily
        foreground: modelData.urgent ? root.hub.urgent : root.hub.fg
        accent: modelData.urgent ? root.hub.urgent : root.hub.accent
        hasCursor: root.searchList.actionIndex === index
        onHovered: function(on) { if (on) root.searchList.actionIndex = index }
        onClicked: root.searchList.choose(index)
      }
    }
  }
}
