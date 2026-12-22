import QtQuick
import qs.Commons
import qs.Ui
import "../../ui"

Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false
  readonly property var wipe: service ? service.wipe : null

  function activate() { wipe.start(0) }

  spacing: Style.space(12)

  PlainLabel {
    hub: root.hub
    width: parent.width
    wrapMode: Text.WordWrap
    text: root.hub.t("wipe.about")
  }
  Item {
    width: parent.width
    implicitHeight: Math.max(minutes.implicitHeight, title.implicitHeight)

    PlainLabel {
      id: title
      hub: root.hub
      anchors.left: parent.left
      anchors.right: minutes.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      wrapMode: Text.WordWrap
      text: root.hub.t("wipe.minutes")
    }
    NumberField {
      id: minutes
      anchors.right: parent.right
      from: 1
      to: 15
      value: root.wipe ? root.wipe.minutes : 1
      foreground: root.hub.fg
      accent: root.hub.accent
      fontFamily: root.hub.fontFamily
      onModified: function(value) { root.service.setValue("wipe", "minutes", value) }
    }
  }
  Button {
    text: root.hub.t("wipe.start")
    iconText: "󰫠"
    bordered: true
    hasCursor: root.active
    foreground: root.hub.fg
    accent: root.hub.accent
    fontFamily: root.hub.fontFamily
    onClicked: root.activate()
  }
}
