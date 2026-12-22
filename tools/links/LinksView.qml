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

  readonly property var links: service ? service.links : null
  readonly property Item focusItem: field
  readonly property var result: Model.clean(field.text)
  readonly property bool wasClean: result.valid && !result.changed
  property bool copied: false

  // Opens with the link that was just copied, if it is one.
  function fill() {
    if (!active || !links) return
    links.readClipboard(function(text) {
      if (!Model.clean(text).valid) return
      field.text = text.trim()
      field.selectAll()
    })
  }

  function copy() {
    if (!result.valid) return
    links.copy(result.url)
    copied = true
  }

  onActiveChanged: if (active) fill(); else { field.text = ""; copied = false }
  Component.onCompleted: fill()

  spacing: Style.space(10)

  TextField {
    id: field
    width: parent.width
    foreground: root.hub.fg
    font.family: root.hub.fontFamily
    placeholderText: root.hub.t("links.placeholder")
    maximumLength: 8192
    onTextChanged: root.copied = false
    onAccepted: root.copy()
  }

  PlainLabel {
    hub: root.hub
    dimmed: true
    visible: field.text !== "" && !root.result.valid
    text: root.hub.t("links.notALink")
    width: parent.width
    wrapMode: Text.WordWrap
  }

  Column {
    visible: root.result.valid
    width: parent.width
    spacing: Style.space(6)

    PlainLabel {
      hub: root.hub
      width: parent.width
      wrapMode: Text.WrapAnywhere
      maximumLineCount: 5
      text: root.result.url
      color: root.wasClean ? root.hub.fg : root.hub.accent
    }
    PlainLabel {
      hub: root.hub
      dimmed: true
      width: parent.width
      wrapMode: Text.WordWrap
      maximumLineCount: 3
      font.pixelSize: Style.font.bodySmall
      text: root.wasClean ? root.hub.t("links.wasClean")
        : [root.result.unwrapped ? root.hub.t("links.unwrapped") : "",
           root.result.removed.length > 0 ? root.hub.t("links.removed").arg(root.result.removed.join(", ")) : ""]
          .filter(function(part) { return part !== "" }).join(" · ")
    }
    Button {
      text: root.hub.t(root.copied ? "common.copied" : "links.copy")
      iconText: root.copied ? "󰄬" : "󰆏"
      bordered: true
      focusable: true
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      onClicked: root.copy()
    }
  }

  PanelSeparator { foreground: root.hub.fg }

  Item {
    width: parent.width
    implicitHeight: Math.max(knob.implicitHeight, words.implicitHeight)

    Column {
      id: words
      anchors.left: parent.left
      anchors.right: knob.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(2)

      PlainLabel { hub: root.hub; width: parent.width; text: root.hub.t("links.auto") }
      PlainLabel {
        hub: root.hub
        dimmed: true
        width: parent.width
        wrapMode: Text.WordWrap
        font.pixelSize: Style.font.caption
        text: root.links && root.links.auto && root.links.lastRemoved.length > 0
          ? root.hub.t("links.lastRemoved").arg(root.links.lastRemoved.join(", ")) : root.hub.t("links.autoAbout")
      }
    }
    ToggleSwitch {
      id: knob
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      activeFocusOnTab: true
      hasCursor: activeFocus
      Keys.onSpacePressed: toggled()
      Keys.onReturnPressed: toggled()
      checked: !!root.links && root.links.auto
      foreground: root.hub.fg
      onToggled: root.links.setAuto(!root.links.auto)
    }
  }
}
