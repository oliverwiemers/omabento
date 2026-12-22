import QtQuick
import qs.Commons
import "../timer/Model.js" as Clock
import "../../ui"

// Black, with the time that is left and the one way out: Escape held alone,
// or the button held. A cloth over the keys holds more than one down.
Look {
  id: root

  property int remaining: 0
  readonly property color ink: "#8a8a8a"
  readonly property int needed: 1500
  readonly property bool holding: escaping || button.pressed
  property bool escaping: false
  property int down: 0
  signal done()

  focus: true
  Keys.onPressed: function(event) {
    event.accepted = true
    if (event.isAutoRepeat) return
    down++
    escaping = event.key === Qt.Key_Escape && down === 1
  }
  Keys.onReleased: function(event) {
    event.accepted = true
    if (event.isAutoRepeat) return
    down = Math.max(0, down - 1)
    escaping = false
  }

  Timer { interval: root.needed; running: root.holding; onTriggered: root.done() }

  MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: function(wheel) { wheel.accepted = true } }

  Column {
    anchors.centerIn: parent
    width: Math.min(parent.width - Style.space(40), Style.space(480))
    spacing: Style.space(14)

    PlainLabel {
      hub: root
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      text: Clock.format(root.remaining * 1000, true)
      color: root.ink
      font.pixelSize: Style.space(56)
    }
    PlainLabel {
      hub: root
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WordWrap
      text: root.t("wipe.off")
      color: root.ink
    }

    Rectangle {
      anchors.horizontalCenter: parent.horizontalCenter
      width: label.implicitWidth + Style.space(36)
      height: Style.space(40)
      radius: Style.cornerRadius
      color: "transparent"
      border.width: 1
      border.color: Qt.alpha(root.ink, 0.6)
      clip: true

      Rectangle {
        height: parent.height
        width: root.holding ? parent.width : 0
        color: Qt.alpha(root.ink, 0.35)
        Behavior on width { NumberAnimation { duration: root.holding ? root.needed : 0 } }
      }
      PlainLabel {
        id: label
        hub: root
        anchors.centerIn: parent
        text: root.t("wipe.hold")
        color: root.ink
      }
      MouseArea { id: button; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor }
    }
  }
}
