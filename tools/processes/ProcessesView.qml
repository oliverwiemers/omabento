import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui
import "../../core/Config.js" as Config
import "../../core/Search.js" as Search
import "../../ui"
import "Model.js" as Model

// Reads only while it is on show, and holds still while a row is armed.
Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false

  property var processes: []
  readonly property string sort: service ? Config.processSort(service.config) : "cpu"
  readonly property Item focusItem: list.focusItem
  readonly property bool asking: ender.asking
  readonly property string status: processes.length > 0 ? hub.number(processes.length) : ""

  onActiveChanged: if (!active) { list.reset(); processes = [] }

  onSortChanged: Qt.callLater(list.toTop)

  function size(bytes) {
    var memory = Model.memorySize(bytes)
    return hub.number(memory.value, memory.decimals) + " " + memory.unit
  }

  readonly property Component headerActions: Component {
    Row {
      spacing: Style.space(4)
      Repeater {
        model: ["cpu", "memory"]
        Button {
          required property string modelData
          text: root.hub.t("processes." + modelData)
          tooltipText: root.hub.t("processes.sortBy").arg(text)
          fontSize: Style.font.bodySmall
          bordered: true
          selected: root.sort === modelData
          foreground: root.hub.fg
          fontFamily: root.hub.fontFamily
          onClicked: root.service.setValue("processes", "sort", modelData)
        }
      }
    }
  }

  Process {
    running: root.active && !!root.service
    command: root.service ? root.service.helper(["processes", "--every", "2"]) : []
    // Open for as long as it should go on; it ends if the shell does.
    stdinEnabled: true
    stdout: SplitParser {
      onRead: function(line) {
        var rows = Model.parse(line)
        if (rows && !list.armed && !waiting.running) root.processes = rows
      }
    }
  }

  // A process takes a moment to go; the next reading then has it right.
  Timer { id: waiting; interval: 300 }

  EndProcess {
    id: ender
    service: root.service
    hub: root.hub
    onFinished: waiting.restart()
  }

  SearchList {
    id: list
    width: parent.width
    hub: root.hub
    placeholder: root.hub.t("processes.search")
    emptyText: root.hub.t("common.loading")
    // Enough to scroll through; the search looks at all of them.
    rows: Model.sorted(root.processes.filter(function(row) {
      return Search.matches(list.query, row.name + " " + row.pid + " " + row.user + " " + row.command)
    }), root.sort).slice(0, 100)

    delegate: ListRow {
      searchList: list
      title: row ? row.name + (row.guarded ? " 󰌾" : "") : ""
      subtitle: row ? row.pid + (row.mine ? "" : " · " + row.user) + " · " + row.command : ""
      trailing: row ? root.hub.number(row.cpu, 1) + " %" : ""
      trailingSubtitle: row ? root.size(row.memory) : ""
    }

    onActivated: function(row) {
      if (row.guarded) arm(row, [{ id: "guarded", text: root.hub.t("processes.guarded") }])
      else arm(row, ender.actionsFor(row, Model.descendants(root.processes, row.pid).length))
    }
    onRemoveRequested: function(row) { activated(row) }
    onActionChosen: function(row, action) { if (action !== "guarded") ender.run(row, action) }
  }
}
