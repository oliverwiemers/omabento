import QtQuick
import Quickshell.Io

// Asks a process to end, or makes it, through libexec/helper.py, which makes
// sure it is still the one that was listed.
Item {
  id: root

  required property var service
  required property var hub

  // Someone else's process takes an administrator's password.
  property bool asking: false

  signal finished()

  function actionsFor(row, children) {
    var actions = [{ id: "end", text: hub.t("processes.end"), urgent: false }]
    if (children > 0) actions.push({ id: "tree", text: hub.tn("processes.endTree", children).arg(hub.number(children)), urgent: false })
    actions.push({ id: "kill", text: hub.t("processes.kill"), urgent: true })
    return actions
  }

  function run(row, action) {
    if (process.running) return
    process.name = row.name
    asking = row.mine !== true
    process.command = service.helper(["signal", String(row.pid), String(row.start), action === "kill" ? "KILL" : "TERM"]
      .concat(action === "tree" ? ["--tree"] : []))
    process.running = true
  }

  Process {
    id: process
    property string name: ""
    onRunningChanged: if (!running) root.asking = false
    stdout: StdioCollector {
      onStreamFinished: {
        var result = ""
        try { result = JSON.parse(text).result } catch (e) {}
        if (result === "denied" || result === "guarded" || result === "")
          root.service.notify("󰐰", root.hub.t("processes.failed"), "“" + process.name + "”", false)
        root.finished()
      }
    }
  }
}
