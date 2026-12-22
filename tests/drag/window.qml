import QtQuick
import Quickshell

// Some other program: red gives a file, orange two, and green takes any.
ShellRoot {
  FloatingWindow {
    title: "other"
    implicitWidth: 400
    implicitHeight: 300

    component Gives: Rectangle {
      id: gives
      property var files: []
      width: 200
      height: 150
      color: "red"
      Drag.dragType: Drag.Automatic
      Drag.supportedActions: Qt.CopyAction
      Drag.mimeData: ({ "text/uri-list": files.join("\r\n") + "\r\n" })
      DragHandler { target: null; onActiveChanged: if (active) gives.Drag.active = true }
    }
    Gives { files: [Quickshell.env("ONE")] }
    Gives { files: [Quickshell.env("ONE"), Quickshell.env("TWO")]; y: 150; color: "orange" }

    DropArea {
      x: 200
      width: 200
      height: 300
      onDropped: function(drop) {
        console.log("TAKEN " + JSON.stringify([drop.urls.map(String), drop.text]))
        drop.accept(Qt.CopyAction)
      }
      Rectangle { anchors.fill: parent; color: "green" }
    }
  }
}
