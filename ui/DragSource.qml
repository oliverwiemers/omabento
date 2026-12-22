import QtQuick
import "../tools/shelf/Model.js" as Shelf

// Hands shelf items (see tools/shelf/Model.js) to whatever they are dropped
// on. It lives beside the rows rather than in one, so it outlasts the row a
// drag began on.
Item {
  id: root

  required property var hub
  property var items: []
  property var picture: null

  signal finished(var items, bool taken)

  function start(things, image, spot) {
    if (hub.dragging || things.length === 0) return
    items = things
    picture = image
    Drag.mimeData = Shelf.mimeData(things)
    // Cleared first: Qt loads a new picture at the size of the last one.
    Drag.imageSource = ""
    Drag.imageSource = image ? image.url : ""
    Drag.hotSpot = spot
    starter.start()
  }

  Drag.dragType: Drag.Automatic
  // No MoveAction, or programs would move files without being asked.
  Drag.supportedActions: Qt.CopyAction | Qt.LinkAction
  Drag.onDragStarted: hub.dragging = true
  Drag.onDragFinished: function(action) {
    var dragged = items
    hub.dragging = false
    items = []
    picture = null
    finished(dragged, action !== Qt.IgnoreAction)
  }

  // The whole drag runs inside the change to active, so not in the handler
  // of a row that may go away meanwhile.
  Timer { id: starter; interval: 0; onTriggered: root.Drag.active = true }

  Component.onDestruction: if (hub) hub.dragging = false
}
