import QtQuick
import Quickshell
import Quickshell.Wayland

// A cover for every monitor. Hyprland's own keys hold still while one of
// them has the keyboard, and one always has.
Item {
  id: root

  required property var service
  required property var wipe

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: cover
      required property var modelData
      screen: modelData
      anchors { top: true; bottom: true; left: true; right: true }
      color: "black"
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "omabento-wipe"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

      ShortcutInhibitor { window: cover; enabled: true }

      WipeCover {
        anchors.fill: parent
        service: root.service
        remaining: root.wipe.remaining
        onDone: root.wipe.stop()
      }
    }
  }
}
