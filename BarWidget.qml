import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The icon in one monitor's bar, and the panel it opens. A running timer
// counts beside the icon, and so do downloads. What is dropped on it goes on
// the shelf.
Panel {
  id: root
  moduleName: "io.github.oliverwiemers.omabento"
  ipcTarget: ""

  readonly property var service: bar && bar.shell ? bar.shell.serviceFor(moduleName) : null
  readonly property var timer: service ? service.timer : null
  readonly property bool vertical: bar ? bar.vertical : false
  readonly property var shelf: service ? service.shelf : null
  readonly property int loading: service && service.downloads ? service.downloads.running.length : 0
  readonly property bool timing: !!timer && timer.active
  readonly property string page: panel.loadedContent ? panel.loadedContent.page : ""

  // Shown while there is no service to ask, as in omarchy agent look plugin.
  property string readout: [timing ? timer.readout : "", loading > 0 ? "󰇚 " + Commons.I18n.formatNumber(loading, 0) : ""]
    .filter(function(part) { return part !== "" }).join("  ")

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  function show(page) {
    var hub = panel.ensureContent()
    if (hub) hub.show(page)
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

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󱒉"
    labelText: root.vertical ? "" : root.readout
    dimmed: root.timing && !root.timer.running && root.loading === 0
    tooltipText: !root.service ? "Omabento" : root.timing ? root.timer.summary + "\n" + root.service.t("bar.rightClick") : "Omabento"
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton && root.timing) root.timer.toggle()
      else root.toggle()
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
