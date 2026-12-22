import QtQuick
import Quickshell.Wayland
import qs.Ui

// The cards' own layer over the monitor in use. While it has the keyboard,
// Tab is its own, whatever Hyprland does with it otherwise.
OverlayWindow {
  id: root

  required property var service
  required property var switcher

  WlrLayershell.namespace: "omabento-switcher"
  shown: switcher.displayed

  ShortcutInhibitor { window: root; enabled: root.shown }

  SwitcherCards {
    anchors.fill: parent
    service: root.service
    windows: root.switcher.windows
    index: root.switcher.index
    shown: root.switcher.displayed
    onStepped: function(delta) { root.switcher.step(delta, false) }
    onPointed: function(index) { root.switcher.index = index }
    onChosen: function(index) { root.switcher.pick(index) }
    onCloseAsked: function(index) { root.switcher.closeWindow(root.switcher.windows[index]) }
    onCancelled: root.switcher.hide()
    // Hyprland tells as well. Whichever comes first.
    onLifted: function(modifiers) {
      if (!(modifiers & (Qt.AltModifier | Qt.MetaModifier | Qt.ControlModifier))) root.switcher.released()
    }
  }
}
