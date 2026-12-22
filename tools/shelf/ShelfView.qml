import QtQuick
import qs.Commons
import qs.Ui
import "../../core/Search.js" as Search
import "../../ui"
import "Model.js" as Model

// The shelf by keyboard. The rows can be dragged out of here, too.
Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false

  readonly property var shelf: service ? service.shelf : null
  readonly property Item focusItem: list.focusItem
  readonly property string status: shelf && shelf.items.length > 0 ? hub.number(shelf.items.length) : ""

  onActiveChanged: {
    if (active && shelf) shelf.refresh()
    if (!active) list.reset()
  }

  readonly property Component headerActions: Component {
    Row {
      spacing: Style.space(4)

      PanelActionButton {
        iconText: "󰆒"
        tooltipText: root.hub.t("shelf.paste") + " (Ctrl+V)"
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.shelf.paste()
      }
      PanelActionButton {
        visible: !!root.shelf && root.shelf.items.length > 0
        iconText: "󰃢"
        tooltipText: root.hub.t("shelf.clear")
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.shelf.clear()
      }
      PanelActionButton {
        iconText: "󱂫"
        tooltipText: root.hub.t("shelf.window") + " (Ctrl+O)"
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.toWindow()
      }
    }
  }

  function toWindow() {
    shelf.show("", true)
    service.close()
  }

  spacing: Style.space(10)

  SearchList {
    id: list
    width: parent.width
    hub: root.hub
    placeholder: root.hub.t("shelf.search")
    emptyText: root.hub.t("shelf.empty")
    rows: (root.shelf ? root.shelf.items : []).filter(function(item) {
      return Search.matches(list.query, item.value)
    }).map(function(item) { return { key: item.id, item: item } })

    delegate: ListRow {
      readonly property var item: row ? row.item : null
      readonly property var about: item && root.shelf ? root.shelf.about[item.value] || null : null
      readonly property bool gone: !!item && !!root.shelf && root.shelf.missing(item)
      searchList: list
      glyph: item ? Model.glyph(item, about) : ""
      title: item ? Model.title(item) : ""
      subtitle: !item ? "" : gone ? root.hub.t("shelf.gone")
        : item.kind === "file" ? root.service.shortPath(item.value) : root.hub.t("shelf.kind." + item.kind)
      trailing: about && about.exists && !about.directory ? root.hub.size(about.size) : ""
      faded: gone
      carries: item && !gone ? [item] : []
    }

    onActivated: function(row) {
      var actions = [{ id: "remove", text: root.hub.t("shelf.remove") }]
      if (!root.shelf.missing(row.item)) {
        if (row.item.kind === "file") actions.unshift({ id: "reveal", text: root.hub.t("files.reveal") })
        actions.unshift({ id: "copy", text: root.hub.t("files.copy") })
        if (row.item.kind !== "text") actions.unshift({ id: "open", text: root.hub.t("files.open") })
      }
      arm(row, actions)
    }
    onRemoveRequested: function(row) { root.shelf.remove([row.item.id]) }
    onActionChosen: function(row, action) {
      if (action === "remove") root.shelf.remove([row.item.id])
      else if (action === "copy") root.shelf.copy([row.item])
      else root.service.closeThen(function() { root.shelf[action](row.item) })
    }
    onCarried: function(items, taken) { root.shelf.carried(items, taken) }
    onShortcut: function(event) {
      if (event.key === Qt.Key_V && query === "") {
        root.shelf.paste()
        event.accepted = true
      } else if (event.key === Qt.Key_O) {
        root.toWindow()
        event.accepted = true
      }
    }
  }

  PanelSeparator { foreground: root.hub.fg }

  SwitchRow {
    hub: root.hub
    title: root.hub.t("shelf.keep")
    about: root.hub.t("shelf.keepAbout")
    checked: !!root.shelf && root.shelf.keep
    onToggled: root.shelf.setKeep(!root.shelf.keep)
  }

  // Dropped on the open panel, it lands here as well.
  DropArea {
    parent: root.hub
    anchors.fill: parent
    enabled: root.active && !root.hub.dragging
    onDropped: function(drop) { if (root.shelf.drop(drop)) drop.accept(Qt.CopyAction) }
  }
}
