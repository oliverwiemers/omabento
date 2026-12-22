import QtQuick
import Quickshell.Io
import "Model.js" as Model

// Removes a program with what only it needed, and what it left in the home
// folder. Like cleaning up, it is seen through when the panel closes.
Item {
  id: root

  required property var service

  property var programs: []
  property bool loaded: false
  // What would go, for the one being looked at.
  property var plan: null
  readonly property bool working: remover.running
  property string target: ""
  property var last: null
  property bool watched: false

  function refresh() { if (!reader.running) reader.running = true }

  function look(row) {
    last = null
    plan = null
    target = row.name
    wanted = row.package
    ask()
  }
  function forget() {
    plan = null
    wanted = ""
  }
  // One that was asked for while the last answer is still on its way comes next.
  property string wanted: ""
  function ask() {
    if (planner.running || wanted === "" || plan) return
    planner.about = wanted
    planner.command = service.system(["plan", wanted])
    planner.running = true
  }

  function remove(paths) {
    if (working || !plan || plan.error !== "") return
    var others = plan.packages.map(function(entry) { return entry.name }).filter(function(name) { return name !== root.plan.package })
    remover.command = service.system(["uninstall", [plan.package].concat(others).join(",")].concat(paths))
    remover.running = true
  }

  Process {
    id: reader
    command: root.service.system(["programs"])
    stdout: StdioCollector {
      onStreamFinished: {
        var rows = Model.parse(text)
        if (rows) root.programs = rows
        root.loaded = true
      }
    }
  }

  Process {
    id: planner
    property string about: ""
    stdout: StdioCollector { onStreamFinished: if (planner.about === root.wanted) root.plan = Model.parsePlan(text) }
    onExited: if (about !== root.wanted) Qt.callLater(root.ask)
  }

  Process {
    id: remover
    stdout: StdioCollector {
      onStreamFinished: {
        var result = Model.parseResult(text)
        root.last = result
        if (result.result === "ok") {
          root.plan = null
          root.refresh()
          if (!root.watched) root.service.notify("󱧙", root.service.t("uninstall.done"), root.target, false)
        }
      }
    }
  }
}
