import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui
import "../../core/Config.js" as Config
import "../../core/Search.js" as Search
import "../../ui"
import "Model.js" as Model

// What is listening on this machine, looked at again every few seconds while
// it is on show.
Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false

  property var ports: []
  property bool loaded: false
  readonly property bool udp: !!service && Config.portsUdp(service.config)
  readonly property Item focusItem: list.focusItem
  readonly property bool asking: ender.asking
  readonly property string status: loaded ? hub.number(ports.length) : ""

  onActiveChanged: if (!active) { list.reset(); ports = []; loaded = false }
  onUdpChanged: refresh.restart()

  readonly property Component headerActions: Component {
    Button {
      text: "UDP"
      tooltipText: root.hub.t("ports.udp")
      fontSize: Style.font.bodySmall
      bordered: true
      selected: root.udp
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      onClicked: root.service.setValue("ports", "udp", !root.udp)
    }
  }

  function scopeName(row) {
    var scope = Model.scope(row.addresses)
    return scope === "some" ? Model.addressText(row.addresses) : hub.t("ports.scope." + scope)
  }

  Timer {
    id: refresh
    interval: 3000
    repeat: true
    triggeredOnStart: true
    running: root.active && !!root.service
    onTriggered: if (!list.armed) reader.running = true
  }

  Process {
    id: reader
    command: root.service ? root.service.helper(["ports"].concat(root.udp ? ["--udp"] : [])) : []
    stdout: StdioCollector {
      onStreamFinished: {
        var rows = Model.parse(text)
        if (!rows || !root.active || list.armed) return
        root.ports = rows
        root.loaded = true
      }
    }
  }

  EndProcess {
    id: ender
    service: root.service
    hub: root.hub
    onFinished: refresh.restart()
  }

  SearchList {
    id: list
    width: parent.width
    hub: root.hub
    placeholder: root.hub.t("ports.search")
    emptyText: root.hub.t(root.loaded ? "ports.empty" : "common.loading")
    rows: root.ports.filter(function(row) {
      return Search.matches(list.query, row.port + " " + row.name + " " + row.unit + " " + row.user + " " + row.command)
    })

    delegate: ListRow {
      searchList: list
      title: row ? row.port + (row.protocol === "udp" ? " UDP" : "") + (row.guarded ? " 󰌾" : "") : ""
      subtitle: row ? (row.pid ? row.pid + " · " + row.command : root.hub.t("ports.otherUser").arg(row.user)) : ""
      trailing: !row ? "" : row.name !== "" ? row.name : row.unit !== "" ? row.unit.replace(/\.service$/, "") : row.user
      trailingSubtitle: row ? root.scopeName(row) : ""
    }

    onActivated: function(row) {
      var actions = Model.url(row) !== "" ? [{ id: "open", text: root.hub.t("ports.open") }] : []
      if (row.pid && !row.guarded) actions = actions.concat(ender.actionsFor(row, 0))
      if (actions.length === 0) actions = [{ id: "none", text: root.hub.t(row.guarded ? "processes.guarded" : "ports.notYours") }]
      arm(row, actions)
    }
    onActionChosen: function(row, action) {
      if (action === "open") {
        var url = Model.url(row)
        root.service.closeThen(function() { root.service.run(["omarchy-launch-browser", url]) })
      } else if (action !== "none") ender.run(row, action)
    }
  }
}
