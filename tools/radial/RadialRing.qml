import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model
import "../../ui"

// The ring itself, over all of `width` and `height`. It opens where the
// pointer is; a surface learns that only once it is under it.
Look {
  id: root

  required property var items
  property bool shown: false
  // Its surface is there, with its real size.
  property bool ready: true
  readonly property int count: items.length
  readonly property real radius: Style.space(count > 6 ? 118 : 104)
  readonly property real reach: radius + Style.space(44)

  property bool found: false
  property bool pointing: false
  property real firstX: 0
  property real firstY: 0
  property real middleX: width / 2
  property real middleY: height / 2
  property int aim: -1

  signal chosen(int index)
  signal cancelled()

  function start(x, y) {
    if (found || !ready) return
    firstX = x
    firstY = y
    middleX = Model.middle(x, width, reach)
    middleY = Model.middle(y, height, reach)
    found = true
  }
  // Near an edge the ring opens beside the pointer, which then points at
  // something without having been moved. That doesn't count.
  function point(x, y) {
    if (!pointing && Math.abs(x - firstX) + Math.abs(y - firstY) < Style.space(14)) return
    pointing = true
    aim = Model.pick(x - middleX, y - middleY, count, Style.space(34))
  }

  Timer {
    interval: 200
    running: root.shown && root.ready && !root.found
    onTriggered: root.start(root.width / 2, root.height / 2)
  }

  focus: true
  Keys.onPressed: function(event) {
    var digit = event.key - Qt.Key_0
    event.accepted = true
    if (event.key === Qt.Key_Escape) cancelled()
    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
      if (aim >= 0) chosen(aim)
    } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down || event.key === Qt.Key_Tab) aim = (aim + 1) % count
    else if (event.key === Qt.Key_Left || event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) aim = (aim < 0 ? count : aim + count - 1) % count
    else if (digit >= 1 && digit <= count) chosen(digit - 1)
    else event.accepted = false
  }

  MouseArea {
    id: pointer
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.AllButtons
    onContainsMouseChanged: if (containsMouse) root.start(mouseX, mouseY)
    onPositionChanged: function(mouse) {
      root.start(mouse.x, mouse.y)
      root.point(mouse.x, mouse.y)
    }
    onClicked: function(mouse) {
      root.point(mouse.x, mouse.y)
      if (mouse.button === Qt.LeftButton && root.aim >= 0) root.chosen(root.aim)
      else root.cancelled()
    }
  }

  Item {
    id: ring
    x: root.middleX
    y: root.middleY
    opacity: root.shown && root.found ? 1 : 0
    scale: root.shown && root.found ? 1 : 0.95
    transformOrigin: Item.TopLeft
    Behavior on opacity { NumberAnimation { duration: Style.duration(root.shown ? 120 : 90); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Style.duration(root.shown ? 120 : 90); easing.type: Easing.OutCubic } }

    Rectangle {
      width: root.reach * 2
      height: width
      x: -width / 2
      y: -height / 2
      radius: width / 2
      color: Qt.alpha(Commons.Color.popups.background, 0.94)
      border.width: Math.max(1, Style.space(2))
      border.color: Commons.Color.popups.border
    }

    Repeater {
      model: root.items

      Rectangle {
        id: spot
        required property var modelData
        required property int index
        readonly property var at: Model.place(index, root.count, root.radius)
        readonly property bool aimed: root.aim === index

        width: Style.space(56)
        height: width
        x: at.x - width / 2
        y: at.y - height / 2
        radius: width / 2
        color: aimed ? root.accent : Qt.alpha(root.fg, 0.07)

        PlainLabel {
          hub: root
          anchors.centerIn: parent
          text: spot.modelData.glyph
          font.pixelSize: Style.font.display
          color: spot.aimed ? Commons.Color.popups.background : root.fg
        }
      }
    }

    PlainLabel {
      hub: root
      width: Style.space(116)
      x: -width / 2
      y: -height / 2
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WordWrap
      maximumLineCount: 3
      text: root.aim >= 0 && root.aim < root.count ? root.items[root.aim].name : ""
    }
  }
}
