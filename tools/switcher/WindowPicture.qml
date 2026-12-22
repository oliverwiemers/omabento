import QtQuick
import Quickshell.Hyprland
import Quickshell.Wayland

// What a window looks like right now, also one on another workspace.
ScreencopyView {
  id: root

  required property string address
  captureSource: {
    var all = Hyprland.toplevels.values
    for (var i = 0; i < all.length; i++)
      if ("0x" + String(all[i].address).replace(/^0x/, "") === root.address) return all[i].wayland
    return null
  }
}
