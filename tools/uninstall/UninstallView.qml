import QtQuick
import qs.Commons
import qs.Ui
import "../../core/Search.js" as Search
import "../../ui"
import "Model.js" as Model

// The programs, and then what goes with the one picked: that page is the
// question, and its button the answer.
Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false

  readonly property var uninstall: service ? service.uninstall : null
  readonly property var plan: uninstall ? uninstall.plan : null
  property bool picked: false
  property var chosen: []
  readonly property bool ready: picked && !!plan && plan.error === "" && plan.running.length === 0
  readonly property int count: ready ? plan.leftovers.length : 0
  // The leftovers, then the button.
  property int cursor: 0

  readonly property bool asking: !!uninstall && uninstall.working
  readonly property Item focusItem: picked ? null : list.focusItem
  readonly property string status: !picked ? "" : !uninstall ? "" : uninstall.working ? hub.t("uninstall.working") : uninstall.target

  Binding { target: root.uninstall; property: "watched"; value: root.active; when: !!root.uninstall }
  onActiveChanged: {
    if (active) begin()
    else {
      list.reset()
      if (!asking) back()
    }
  }
  Component.onCompleted: begin()
  onUninstallChanged: begin()
  function begin() { if (active && uninstall) uninstall.refresh() }

  onPlanChanged: {
    if (plan) {
      chosen = plan.error === "" ? Model.ticked(plan) : []
      // `count` itself catches up only after this.
      cursor = plan.error === "" ? plan.leftovers.length : 0
    } else if (picked && uninstall.last && uninstall.last.result === "ok") leave()
  }

  function pick(row) {
    uninstall.look(row)
    picked = true
    Qt.callLater(hub.focusPage)
  }
  function leave() {
    picked = false
    Qt.callLater(hub.focusPage)
  }
  function back() {
    if (!picked) return false
    if (!asking) {
      leave()
      uninstall.forget()
      uninstall.last = null
    }
    return true
  }

  function move(dx, dy) { if (ready) cursor = Math.max(0, Math.min(count, cursor + dy)) }
  function activate() {
    if (!ready || asking) return
    if (cursor < count) chosen = Model.flipped(chosen, plan.leftovers[cursor].path)
    else uninstall.remove(chosen)
  }

  function outcome(last) {
    if (!last) return ""
    if (last.result === "ok") {
      var words = last.trashed > 0 ? hub.tn("uninstall.doneTrashed", last.trashed).arg(uninstall.target).arg(hub.number(last.trashed))
        : hub.t("uninstall.doneName").arg(uninstall.target)
      return last.kept.length > 0 ? words + " " + hub.t("uninstall.kept").arg(last.kept.map(service.shortPath).join(", ")) : words
    }
    if (last.result === "denied") return hub.t("common.denied")
    if (last.result === "running") return hub.t("uninstall.running").arg(last.by)
    if (last.result === "changed") return hub.t("uninstall.changed")
    return hub.t("common.failed").arg(last.message)
  }

  function problem(plan) {
    if (plan.error === "needed") return hub.t("uninstall.neededBy").arg(plan.by)
    if (plan.error === "omarchy") return hub.t("uninstall.guard.omarchy")
    if (plan.error === "system") return hub.t("uninstall.guard.system")
    if (plan.error !== "") return hub.t("common.failed").arg(plan.by)
    return plan.running.length > 0 ? hub.t("uninstall.running").arg(plan.running.join(", ")) : ""
  }

  spacing: Style.space(10)

  SearchList {
    id: list
    visible: !root.picked
    width: parent.width
    hub: root.hub
    placeholder: root.hub.t("uninstall.search")
    emptyText: root.hub.t(root.uninstall && root.uninstall.loaded ? "uninstall.empty" : "common.loading")
    rows: (root.uninstall ? root.uninstall.programs : []).filter(function(row) {
      return Search.matches(list.query, row.name + " " + row.package + " " + row.about)
    })

    delegate: ListRow {
      searchList: list
      glyph: !row ? "" : row.app ? "󰣆" : "󰏖"
      title: row ? row.name + (Model.locked(row) ? " 󰌾" : "") : ""
      subtitle: row ? (row.name !== row.package ? row.package + " · " : "") + row.about : ""
      trailing: row ? root.hub.size(row.size) : ""
      trailingSubtitle: row ? row.version : ""
    }

    onActivated: function(row) {
      if (!Model.locked(row)) root.pick(row)
      else arm(row, [{ id: "none", text: row.guard !== "" ? root.hub.t("uninstall.guard." + row.guard)
        : root.hub.t("uninstall.neededBy").arg(row.neededBy.join(", ")) }])
    }
  }

  PlainLabel {
    hub: root.hub
    dimmed: true
    visible: text !== ""
    width: parent.width
    wrapMode: Text.WordWrap
    maximumLineCount: 5
    font.pixelSize: root.picked ? Style.font.body : Style.font.bodySmall
    text: !root.uninstall ? "" : root.picked && !root.plan && !root.uninstall.last ? root.hub.t("common.loading")
      : root.picked && root.plan && !root.uninstall.last ? root.problem(root.plan)
      : !root.uninstall.working ? root.outcome(root.uninstall.last) : ""
  }

  Column {
    visible: root.ready
    width: parent.width
    spacing: Style.space(6)

    PlainLabel {
      hub: root.hub
      width: parent.width
      wrapMode: Text.WordWrap
      maximumLineCount: 6
      text: !root.ready ? "" : root.plan.packages.length === 1
        ? root.hub.t("uninstall.package").arg(root.plan.package)
        : root.hub.tn("uninstall.packages", root.plan.packages.length - 1).arg(root.plan.package).arg(root.hub.number(root.plan.packages.length - 1))
          .arg(root.plan.packages.filter(function(entry) { return entry.name !== root.plan.package }).map(function(entry) { return entry.name }).join(", "))
    }

    PanelSectionHeader {
      visible: root.count > 0
      text: root.hub.t("uninstall.leftovers")
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
    }

    Repeater {
      model: root.ready ? root.plan.leftovers : []

      CursorSurface {
        id: leftover
        required property var modelData
        required property int index
        readonly property bool on: root.chosen.indexOf(modelData.path) !== -1
        width: root.width
        height: Style.space(40)
        foreground: root.hub.fg
        hasCursor: root.cursor === index

        PlainLabel {
          id: box
          hub: root.hub
          x: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          text: leftover.on ? "󰄵" : "󰄱"
          color: leftover.on ? root.hub.accent : root.hub.dim
          font.pixelSize: Style.font.iconLarge
        }
        Column {
          anchors.left: box.right
          anchors.leftMargin: Style.space(8)
          anchors.right: weight.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)

          PlainLabel { hub: root.hub; width: parent.width; elide: Text.ElideMiddle; text: root.service.shortPath(leftover.modelData.path) }
          PlainLabel {
            hub: root.hub
            dimmed: true
            width: parent.width
            font.pixelSize: Style.font.caption
            text: root.hub.t("uninstall.kind." + leftover.modelData.kind)
          }
        }
        PlainLabel {
          id: weight
          hub: root.hub
          dimmed: !leftover.on
          anchors.right: parent.right
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          text: root.hub.size(leftover.modelData.size)
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            root.cursor = leftover.index
            root.activate()
          }
        }
      }
    }

    Item { width: 1; height: Style.space(2) }

    Button {
      text: root.ready ? root.hub.t("uninstall.go").arg(root.hub.size(Model.total(root.plan, root.chosen))) : ""
      iconText: "󱧙"
      bordered: true
      enabled: !root.asking
      foreground: root.hub.urgent
      accent: root.hub.urgent
      fontFamily: root.hub.fontFamily
      hasCursor: root.ready && root.cursor === root.count
      onClicked: {
        root.cursor = root.count
        root.activate()
      }
    }
  }
}
