import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "ui"

// The icon in one monitor's bar, and the panel it opens. Beside it is what is
// under way: a timer, downloads, music. What is dropped on them goes on the
// shelf.
Panel {
  id: root
  moduleName: "io.github.oliverwiemers.omabento"
  ipcTarget: ""

  readonly property var service: bar && bar.shell ? bar.shell.serviceFor(moduleName) : null
  readonly property bool vertical: bar ? bar.vertical : false
  readonly property var shelf: service ? service.shelf : null
  readonly property string page: panel.loadedContent ? panel.loadedContent.page : ""

  implicitWidth: content.implicitWidth
  implicitHeight: content.implicitHeight

  function show(page) {
    var hub = panel.ensureContent()
    if (hub) hub.show(page)
  }

  // A tool's page, or away with it when it is open.
  function showTool(id) {
    if (opened && page === id) close()
    else if (opened) show(id)
    else {
      service.requestedPage = id
      open()
    }
  }

  onOpenedChanged: {
    if (!service) return
    if (opened) {
      service.openWidget = root
      // Back to the box, unless something half written was left open.
      var hub = panel.ensureContent()
      show(service.requestedPage || (hub && hub.view && hub.view.unfinished ? hub.page : "home"))
      service.requestedPage = ""
    } else if (service.openWidget === root) {
      service.openWidget = null
    }
  }

  Component.onDestruction: if (service && service.openWidget === root) service.openWidget = null

  Grid {
    id: content
    anchors.fill: parent
    columns: root.vertical ? 1 : 10

    Repeater {
      model: root.service ? root.service.activities : []

      BarSegment {
        required property string modelData
        activity: modelData
        service: root.service
        bar: root.bar
        onOpened: root.showTool(modelData)
      }
    }

    BarIconButton {
      id: button
      bar: root.bar
      text: "󱒉"
      tooltipText: "Omabento"
      onPressed: root.toggle()
    }
  }

  DropArea {
    anchors.fill: parent
    enabled: !!root.shelf
    onEntered: function(drag) {
      if (root.shelf.dragging) drag.accepted = false
      else {
        var window = root.QsWindow.window
        root.shelf.show(window && window.screen ? window.screen.name : "", false)
      }
    }
    onDropped: function(drop) { if (root.shelf.drop(drop)) drop.accept(Qt.CopyAction) }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    yielding: !!panel.loadedContent && panel.loadedContent.yielding
    focusTarget: panel.loadedContent ? panel.loadedContent.focusItem : null
    contentWidth: panel.fittedContentWidth(Style.space(420))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: Hub {
      anchors.fill: parent
      service: root.service
      active: root.opened
      fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
      onCloseRequested: root.close()
      onPanelSwitchRequested: function(direction) { root.switchPanel(direction) }
    }
  }
}
