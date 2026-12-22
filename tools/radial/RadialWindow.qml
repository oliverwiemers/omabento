import QtQuick
import Quickshell.Wayland
import qs.Commons
import qs.Ui

// The ring's own layer over the monitor in use.
OverlayWindow {
  id: root

  required property var service
  required property var radial

  WlrLayershell.namespace: "omabento-radial"
  shown: radial.shown || lingering
  // As long as the ring takes to fade.
  property bool lingering: false
  Component.onCompleted: radial.fading = true
  Component.onDestruction: radial.fading = false

  Connections {
    target: root.radial
    function onShownChanged() {
      if (root.radial.shown) return
      root.lingering = true
      gone.restart()
    }
  }
  Timer {
    id: gone
    interval: Style.duration(90) + 10
    onTriggered: {
      root.lingering = false
      root.radial.fading = false
    }
  }

  // Once it is known which monitor this is.
  function follow() {
    if (!radial.shown || !radial.pointerKnown || !ring.ready) return
    ring.start(radial.pointerX - targetScreen.x, radial.pointerY - targetScreen.y)
    ring.point(radial.pointerX - targetScreen.x, radial.pointerY - targetScreen.y)
  }
  Connections {
    target: root.radial
    function onMoved() { root.follow() }
  }

  RadialRing {
    id: ring
    anchors.fill: parent
    service: root.service
    items: root.radial.items
    shown: root.radial.shown
    ready: root.geometryReady && width === root.width && height === root.height
    onReadyChanged: root.follow()
    onAimChanged: root.radial.aim = aim
    onChosen: function(index) { root.radial.choose(index) }
    onCancelled: root.radial.close()
  }
}
