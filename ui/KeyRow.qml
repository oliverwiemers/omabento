import QtQuick
import qs.Commons
import qs.Ui

// On the page of a tool that opens with a key: which one, and a way to pick it.
Item {
  id: root

  required property var hub
  required property string action
  readonly property var service: hub.service
  readonly property var labels: service && service.keys ? service.keys.labelsFor(action) : []

  // The keys tool has them all; it comes along when it is needed.
  function pick() {
    if (!service.keys) service.setTool("keys", true)
    Qt.callLater(function() {
      if (!root.service.keys) return
      root.service.keys.requested = root.action
      root.hub.show("keys")
    })
  }

  width: parent ? parent.width : 0
  implicitHeight: Math.max(words.implicitHeight, button.implicitHeight)

  Column {
    id: words
    anchors.left: parent.left
    anchors.right: button.left
    anchors.rightMargin: Style.space(8)
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(2)

    PlainLabel { hub: root.hub; width: parent.width; text: root.hub.t("keys.opensWith") }
    PlainLabel {
      hub: root.hub
      dimmed: true
      width: parent.width
      wrapMode: Text.WordWrap
      font.pixelSize: Style.font.caption
      text: root.labels.length > 0 ? root.labels.join(", ") : root.hub.t("keys.noneYet")
    }
  }
  Button {
    id: button
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    text: root.hub.t(root.labels.length > 0 ? "keys.another" : "keys.choose")
    bordered: true
    focusable: true
    foreground: root.hub.fg
    fontFamily: root.hub.fontFamily
    fontSize: Style.font.bodySmall
    onClicked: root.pick()
  }
}
