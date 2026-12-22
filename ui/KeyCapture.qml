import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import "../core/Binds.js" as Binds

// Waits for a key combination or a mouse button. While it has the keyboard,
// Hyprland's own bindings hold still, so those can be picked as well.
Rectangle {
  id: root

  required property var hub
  // Mouse buttons count, and keys that nobody can type with.
  property bool forTrigger: true
  property string problem: ""
  // { trigger, label, code }
  signal captured(var found)

  function take(found) {
    if (!found) return
    if (found.error) problem = hub.t("keys.error." + found.error)
    else {
      problem = ""
      captured(found)
    }
  }

  onVisibleChanged: problem = ""

  width: parent ? parent.width : 0
  height: Style.space(96)
  radius: Style.cornerRadius
  color: Qt.alpha(hub.fg, 0.05)
  border.width: 1
  border.color: activeFocus ? hub.accent : Qt.alpha(hub.fg, 0.3)
  activeFocusOnTab: true

  ShortcutInhibitor {
    window: root.QsWindow.window
    enabled: root.visible && root.activeFocus
  }

  Keys.priority: Keys.BeforeItem
  Keys.onPressed: function(event) {
    // Escape alone goes back, as everywhere.
    if (event.key === Qt.Key_Escape && event.modifiers === Qt.NoModifier) return
    event.accepted = true
    if (event.isAutoRepeat) return
    var found = Binds.fromKey(event.key, event.modifiers, event.nativeScanCode, root.forTrigger)
    if (found) root.take(found)
  }

  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    onPressed: function(mouse) {
      root.forceActiveFocus()
      if (mouse.button !== Qt.LeftButton && root.forTrigger) root.take(Binds.fromButton(mouse.button, mouse.modifiers))
    }
  }

  Column {
    anchors.centerIn: parent
    width: parent.width - Style.space(24)
    spacing: Style.space(6)

    PlainLabel {
      hub: root.hub
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WordWrap
      text: root.hub.t(!root.activeFocus ? "keys.clickFirst" : root.forTrigger ? "keys.pressAny" : "keys.pressKeys")
    }
    PlainLabel {
      hub: root.hub
      visible: text !== ""
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WordWrap
      color: root.hub.urgent
      font.pixelSize: Style.font.bodySmall
      text: root.problem
    }
  }
}
