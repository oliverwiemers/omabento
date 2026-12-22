import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import "OMABENTO" as Omabento

// As much of Omarchy's bar as Omabento's widget needs.
ShellRoot {
  Omabento.Service { id: service; shell: bar.shell }

  PanelWindow {
    id: strip
    anchors { top: true; left: true; right: true }
    implicitHeight: 30
    color: "#222"

    QtObject {
      id: bar
      property string position: "top"
      property bool vertical: false
      property int barSize: 30
      property string fontFamily: Style.font.family
      property color foreground: "white"
      property var activePopout: null
      property var shell: QtObject {
        function serviceFor(id) { return service }
        function summon(id, payload) { widget.open(); return true }
      }
      function requestPopout(key) { activePopout = key }
      function releasePopout(key) { activePopout = null }
      function showTooltip() {}
      function hideTooltip() {}
    }
    Omabento.BarWidget {
      id: widget
      x: 600
      height: 30
      bar: bar
    }
  }

  // Where the middle of each thing beside the icon is.
  function segments(item, found) {
    for (var i = 0; i < item.children.length; i++) {
      var child = item.children[i]
      if (child.activity !== undefined) found[child.activity] = Math.round(child.mapToItem(null, child.width / 2, 0).x)
      else segments(child, found)
    }
    return found
  }

  // Where things are, for the pointer.
  Timer {
    interval: 100
    running: true
    repeat: true
    property string last: ""
    onTriggered: {
      var hub = widget.show ? widget.page : ""
      var line = JSON.stringify({ icon: Math.round(widget.x + widget.width - 15), page: hub, open: widget.opened, segments: segments(widget, {}), shelf: !!service.shelf && service.shelf.shown,
                                  items: service.shelf ? service.shelf.items.map(function(item) { return item.value }) : null,
                                  drawn: service.shelf ? service.shelf.items.filter(function(item) { return service.shelf.preview(item.value) !== "" }).length : 0,
                                  radial: !!service.radial && service.radial.shown, aim: service.radial ? service.radial.aim : -1,
                                  switcher: !!service.switcher && service.switcher.shown, index: service.switcher ? service.switcher.index : -1,
                                  timing: !!service.timer && service.timer.running, words: service.music ? service.music.words : "",
                                  wipe: !!service.wipe && service.wipe.running })
      if (line !== last) console.log("STATE " + line)
      last = line
    }
  }
}
