import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "core/Registry.js" as Registry
import "ui"

// What the panel holds: the box with every tool, one tool, or the settings.
//
// A page is an Item with `hub`, `service` and `active` (the panel is open on
// it), and an implicitHeight. It may also have
//   focusItem          the field that takes the keyboard when it opens
//   status             a few words beside the title
//   headerActions      a Component for the end of the title row
//   unfinished         something is being written; the panel opens on it again
//   asking             waiting for a password dialog, which needs the keyboard
//   back()             true if it had a step of its own to go back
//   move(dx, dy), activate(), remove(), textKey(text)
// which are called while no field of its own has the keyboard.
Look {
  id: root

  property bool active: false
  property string page: "home"

  // The panel makes way for a drag out of it, and for a password dialog.
  readonly property bool yielding: dragging || (!!view && view.asking === true)

  readonly property Item view: pageLoader.item
  readonly property Item focusItem: view && view.focusItem ? view.focusItem : catcher
  readonly property var tool: Registry.tool(page)

  signal closeRequested()
  signal panelSwitchRequested(int direction)

  implicitHeight: column.implicitHeight

  function pageUrl(name) {
    if (name === "home") return Qt.resolvedUrl("ui/HomeView.qml")
    if (name === "settings") return Qt.resolvedUrl("ui/SettingsView.qml")
    var entry = Registry.tool(name)
    return entry ? Qt.resolvedUrl(entry.view) : ""
  }

  function show(name) {
    var next = service && !service.validPage(name) ? "home" : name
    if (next !== page || !pageLoader.item) {
      page = next
      pageLoader.setSource(pageUrl(next), { hub: root, service: service, active: Qt.binding(function() { return root.active }) })
    }
    Qt.callLater(focusPage)
  }

  function focusPage() { if (root.active) root.focusItem.forceActiveFocus() }

  function back() {
    if (view && typeof view.back === "function" && view.back()) return
    if (page === "home") closeRequested()
    else show("home")
  }

  // A tool switched off while it is on show gives way to the box.
  Connections {
    target: root.service
    function onEnabledToolsChanged() {
      if (root.page !== "home" && !root.service.validPage(root.page)) root.show("home")
    }
  }

  // Escape in a field that had no use for it.
  Keys.onEscapePressed: back()

  PanelKeyCatcher {
    id: catcher
    anchors.fill: parent
    // While a field has the keyboard, every key is the field's.
    blocked: !activeFocus

    function pass(name, a, b) {
      if (root.view && typeof root.view[name] === "function") root.view[name](a, b)
    }

    onMoveRequested: function(dx, dy) { pass("move", dx, dy) }
    onActivateRequested: pass("activate")
    onDeleteRequested: pass("remove")
    onCloseRequested: root.back()
    onTabRequested: function(direction) {
      if (root.page === "home") {
        root.panelSwitchRequested(direction)
        return
      }
      var next = catcher.nextItemInFocusChain(direction > 0)
      if (next) next.forceActiveFocus(direction > 0 ? Qt.TabFocusReason : Qt.BacktabFocusReason)
    }
    onTextKey: function(text, modifiers) {
      if (!(modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) pass("textKey", text)
    }

    Column {
      id: column
      width: parent.width
      spacing: Style.space(12)

      Item {
        width: parent.width
        implicitHeight: Math.max(backButton.implicitHeight, titles.implicitHeight, actions.implicitHeight)

        PanelActionButton {
          id: backButton
          visible: root.page !== "home"
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          iconText: Commons.I18n.rightToLeft ? "󰅂" : "󰅁"
          tooltipText: root.t("common.back")
          foreground: root.fg
          fontFamily: root.fontFamily
          onClicked: root.back()
        }

        Row {
          id: titles
          anchors.left: backButton.visible ? backButton.right : parent.left
          anchors.leftMargin: backButton.visible ? Style.space(6) : 0
          anchors.right: actions.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(8)

          PlainLabel {
            hub: root
            id: titleGlyph
            anchors.verticalCenter: parent.verticalCenter
            text: root.tool ? root.tool.glyph : root.page === "settings" ? "󰒓" : "󱒉"
            font.pixelSize: Style.font.iconLarge
          }
          PlainLabel {
            hub: root
            id: title
            anchors.verticalCenter: parent.verticalCenter
            text: root.tool ? root.t("tool." + root.page + ".name") : root.page === "settings" ? root.t("settings.title") : "Omabento"
            font.pixelSize: Style.font.title
            font.bold: true
          }
          PlainLabel {
            hub: root
            dimmed: true
            anchors.baseline: title.baseline
            width: Math.max(0, titles.width - titleGlyph.width - title.width - titles.spacing * 2)
            text: root.view && root.view.status !== undefined ? root.view.status : ""
            font.pixelSize: Style.font.bodySmall
          }
        }

        Row {
          id: actions
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(4)

          Loader {
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: root.view && root.view.headerActions ? root.view.headerActions : null
          }
          PanelActionButton {
            visible: root.page === "home"
            iconText: "󰒓"
            tooltipText: root.t("settings.title")
            foreground: root.fg
            fontFamily: root.fontFamily
            onClicked: root.show("settings")
          }
        }
      }

      PlainLabel {
        hub: root
        visible: !!root.service && root.service.configBroken
        width: parent.width
        wrapMode: Text.WordWrap
        color: root.urgent
        font.pixelSize: Style.font.bodySmall
        text: root.service ? root.t("settings.broken").arg(root.service.shortPath(root.service.configPath)) : ""
      }

      PlainLabel {
        hub: root
        visible: !!root.service && root.service.unsavable !== ""
        width: parent.width
        wrapMode: Text.WordWrap
        color: root.urgent
        font.pixelSize: Style.font.bodySmall
        text: visible ? root.t("settings.unsavable").arg(root.service.shortPath(root.service.unsavable)) : ""
      }

      Column {
        readonly property string copy: root.service && root.service.kept.length > 0 ? root.service.kept[0] : ""
        visible: copy !== ""
        width: parent.width
        spacing: Style.space(6)

        PlainLabel {
          hub: root
          width: parent.width
          wrapMode: Text.WordWrap
          font.pixelSize: Style.font.bodySmall
          text: parent.visible ? root.t("settings.kept").arg(root.service.shortPath(parent.copy)) : ""
        }
        Row {
          id: choices
          readonly property string copy: parent.copy
          spacing: Style.space(6)

          Button {
            text: root.t("files.reveal")
            bordered: true
            foreground: root.fg
            fontFamily: root.fontFamily
            onClicked: {
              var copy = choices.copy
              root.service.closeThen(function() { root.service.reveal(copy) })
            }
          }
          Button {
            text: root.t("files.trash")
            bordered: true
            foreground: root.fg
            fontFamily: root.fontFamily
            onClicked: root.service.discard(choices.copy)
          }
        }
      }

      Loader {
        id: pageLoader
        width: parent.width
        onLoaded: Qt.callLater(root.focusPage)
      }
    }
  }
}
