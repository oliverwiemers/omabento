import QtQuick
import qs.Commons
import qs.Ui
import "../../core/Search.js" as Search
import "../../ui"
import "Model.js" as Model

Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false

  readonly property var cleanup: service ? service.cleanup : null
  readonly property Item focusItem: list.focusItem
  readonly property bool asking: !!cleanup && cleanup.asking
  readonly property string status: !cleanup ? "" : cleanup.working ? hub.t("cleanup.working")
    : cleanup.rows.length > 0 ? hub.size(Model.total(cleanup.rows)) : ""

  Binding { target: root.cleanup; property: "watched"; value: root.active; when: !!root.cleanup }
  onActiveChanged: if (active) begin(); else list.reset()
  Component.onCompleted: begin()
  onCleanupChanged: begin()

  function begin() {
    if (!active || !cleanup) return
    cleanup.last = null
    cleanup.scan()
  }

  function title(row) {
    return row.kind === "cache" ? row.name : hub.t("cleanup." + row.kind)
  }

  // What it is, and what it means to be without it.
  function about(row) {
    if (row.by !== "") return hub.t("cleanup.usedBy").arg(row.by)
    if (row.kind === "orphans") return row.names.join(", ")
    var words = hub.tn("cleanup." + row.kind + "About", row.count)
    return row.count > 0 ? words.arg(hub.number(row.count)) : words
  }

  function outcome(last) {
    if (last.result === "ok" || last.result === "partly") return hub.t(last.result === "ok" ? "cleanup.freed" : "cleanup.partly").arg(hub.size(last.freed))
    if (last.result === "busy") return hub.t("cleanup.usedBy").arg(last.by)
    if (last.result === "denied") return hub.t("common.denied")
    return last.result === "failed" ? hub.t("common.failed").arg(last.message) : ""
  }

  readonly property Component headerActions: Component {
    PanelActionButton {
      iconText: "󰑐"
      tooltipText: root.hub.t("cleanup.again")
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      onClicked: root.begin()
    }
  }

  spacing: Style.space(10)

  SearchList {
    id: list
    width: parent.width
    hub: root.hub
    placeholder: root.hub.t("cleanup.search")
    emptyText: root.hub.t(root.cleanup && root.cleanup.loaded ? "cleanup.empty" : "common.loading")
    rows: (root.cleanup ? root.cleanup.rows : []).filter(function(row) { return Search.matches(list.query, root.title(row) + " " + row.names.join(" ")) })

    delegate: ListRow {
      searchList: list
      glyph: row ? Model.GLYPHS[row.kind] : ""
      title: row ? root.title(row) : ""
      subtitle: row ? root.about(row) : ""
      trailing: row ? root.hub.size(row.size) : ""
      faded: !!row && (row.by !== "" || (root.cleanup.working && root.cleanup.target === row.key))
    }

    onActivated: function(row) {
      if (root.cleanup.working) return
      if (row.by !== "") arm(row, [{ id: "none", text: root.hub.t("cleanup.quitFirst").arg(row.by) }])
      else arm(row, [{ id: "clean", text: root.hub.t(row.kind === "orphans" ? "cleanup.uninstall" : "cleanup.delete"), urgent: true },
                     { id: "none", text: root.hub.t("common.cancel") }])
    }
    onRemoveRequested: function(row) { activated(row) }
    onActionChosen: function(row, action) { if (action === "clean") root.cleanup.clean(row.key) }
  }

  PlainLabel {
    hub: root.hub
    visible: text !== ""
    dimmed: true
    width: parent.width
    wrapMode: Text.WordWrap
    maximumLineCount: 3
    font.pixelSize: Style.font.bodySmall
    text: root.cleanup && root.cleanup.last && !root.cleanup.working ? root.outcome(root.cleanup.last) : ""
  }
}
