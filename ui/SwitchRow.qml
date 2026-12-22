import QtQuick
import qs.Commons
import qs.Ui

// A setting at the foot of a page: what it does, and its switch.
Item {
  id: root

  required property var hub
  property string title: ""
  property string about: ""
  property bool checked: false
  signal toggled()

  width: parent ? parent.width : 0
  implicitHeight: Math.max(knob.implicitHeight, words.implicitHeight)

  Column {
    id: words
    anchors.left: parent.left
    anchors.right: knob.left
    anchors.rightMargin: Style.space(8)
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(2)

    PlainLabel { hub: root.hub; width: parent.width; text: root.title }
    PlainLabel {
      hub: root.hub
      dimmed: true
      visible: text !== ""
      width: parent.width
      wrapMode: Text.WordWrap
      font.pixelSize: Style.font.caption
      text: root.about
    }
  }
  ToggleSwitch {
    id: knob
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    activeFocusOnTab: true
    hasCursor: activeFocus
    Keys.onSpacePressed: root.toggled()
    Keys.onReturnPressed: root.toggled()
    checked: root.checked
    foreground: root.hub.fg
    onToggled: root.toggled()
  }
}
