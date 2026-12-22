import QtQuick

// A strip of loudness, the present at its end.
Row {
  id: root

  // 0 to 1 each, newest last.
  property var levels: []
  property int count: 48
  property color color: "white"

  readonly property real step: width / count
  spacing: Math.max(1, Math.round(step * 0.35))

  Repeater {
    model: root.count

    Item {
      required property int index
      readonly property int place: root.levels.length - root.count + index
      width: Math.max(1, (root.width + root.spacing) / root.count - root.spacing)
      height: root.height

      Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        // Silence is a dot, so the strip is there before the sound is.
        height: Math.max(width, Math.round(parent.height * (parent.place >= 0 ? root.levels[parent.place] : 0)))
        radius: width / 2
        color: root.color
      }
    }
  }
}
