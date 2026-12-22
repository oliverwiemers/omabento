import QtQuick
import qs.Commons
import qs.Ui
import "../../ui"
import "Model.js" as Model

Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false

  readonly property var devices: service ? service.devices : null
  readonly property var list: devices ? devices.list : []

  spacing: Style.space(10)

  PlainLabel {
    hub: root.hub
    visible: root.list.length === 0
    dimmed: true
    width: parent.width
    topPadding: Style.space(10)
    bottomPadding: Style.space(10)
    horizontalAlignment: Text.AlignHCenter
    wrapMode: Text.WordWrap
    text: root.hub.t("devices.empty")
  }

  Column {
    visible: root.list.length > 0
    width: parent.width
    spacing: Style.space(2)

    Repeater {
      model: root.list

      Item {
        id: row
        required property var modelData
        readonly property bool low: root.devices.limit > 0 && !modelData.charging && modelData.percent <= root.devices.limit
        width: root.width
        height: Style.space(36)

        PlainLabel {
          id: mark
          hub: root.hub
          x: Style.space(10)
          width: Style.space(24)
          anchors.verticalCenter: parent.verticalCenter
          text: row.modelData.glyph
          font.pixelSize: Style.font.iconLarge
        }
        PlainLabel {
          hub: root.hub
          anchors.left: mark.right
          anchors.leftMargin: Style.space(8)
          anchors.right: charge.left
          anchors.rightMargin: Style.space(10)
          anchors.verticalCenter: parent.verticalCenter
          text: row.modelData.name !== "" ? row.modelData.name : root.hub.t("devices.unnamed")
        }
        PlainLabel {
          id: charge
          hub: root.hub
          anchors.right: parent.right
          anchors.rightMargin: Style.space(10)
          anchors.verticalCenter: parent.verticalCenter
          color: row.low ? root.hub.urgent : root.hub.fg
          text: Model.batteryGlyph(row.modelData.percent, row.modelData.charging) + " " + root.hub.t("common.percent").arg(root.hub.number(row.modelData.percent))
        }
      }
    }
  }

  PanelSeparator { foreground: root.hub.fg }

  Item {
    width: parent.width
    implicitHeight: Math.max(limit.implicitHeight, words.implicitHeight)

    Column {
      id: words
      anchors.left: parent.left
      anchors.right: limit.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(2)

      PlainLabel { hub: root.hub; width: parent.width; text: root.hub.t("devices.warnAt") }
      PlainLabel {
        hub: root.hub
        dimmed: true
        width: parent.width
        wrapMode: Text.WordWrap
        font.pixelSize: Style.font.caption
        text: root.hub.t("devices.warnAtAbout")
      }
    }
    NumberField {
      id: limit
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      from: 0
      to: 50
      stepSize: 5
      value: root.devices ? root.devices.limit : 0
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      onModified: function(value) { root.devices.setLimit(value) }
    }
  }

  SwitchRow {
    hub: root.hub
    title: root.hub.t("devices.sleepOff")
    about: root.hub.t("devices.sleepOffAbout")
    checked: !!root.devices && root.devices.sleepOff
    onToggled: root.devices.setSleepOff(!root.devices.sleepOff)
  }
}
