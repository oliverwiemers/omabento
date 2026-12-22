import QtQuick
import qs.Commons
import qs.Ui
import "../../core/Actions.js" as Actions
import "../../core/Binds.js" as Binds
import "../../core/Search.js" as Search
import "../../ui"

// The list of keys, and the way to a new one: press it, settle who else has
// it, say what it does.
Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false
  readonly property var keys: service ? service.keys : null

  // list, key, taken, action or text
  property string step: "list"
  // What has been said so far: { trigger, label, code, replace, action }.
  property var draft: ({})
  // The name of the key being changed.
  property string former: ""
  property var takenBy: []
  // What the text is for: run or press.
  property string textKind: ""

  readonly property Item focusItem: step === "list" ? list.focusItem : step === "key" ? capture
    : step === "taken" ? replaceButton : step === "action" ? choices.focusItem : textKind === "press" ? sender : command
  readonly property string status: step === "list" ? (keys && keys.list.length > 0 ? hub.number(keys.list.length) : "")
    : draft.trigger ? keys.label(draft) : ""
  readonly property bool unfinished: step !== "list"

  function go(next) {
    if (next === "list") list.reset()
    step = next
    Qt.callLater(hub.focusPage)
  }

  function begin(entry, action) {
    draft = action ? { action: action } : ({})
    former = entry ? entry.name : ""
    service.compositor.look()
    go("key")
  }

  function back() {
    if (step === "list") return false
    if (step === "text") go("action")
    else go("list")
    return true
  }

  function amend(values) { draft = Object.assign({}, draft, values) }

  function picked(found) {
    // Once it is taken over, Hyprland no longer tells whose it was.
    var present = keys.entry(Binds.nameOf(found.trigger))
    var replaced = present !== null && present.replace
    amend({ trigger: found.trigger, label: found.label, code: found.code, replace: replaced })
    takenBy = replaced ? [] : keys.users(draft)
    if (takenBy.length > 0) go("taken")
    else settle()
  }

  function settle() {
    if (draft.action) finish(draft.action)
    else {
      choices.reset()
      go("action")
    }
  }

  function chosen(id) {
    if (id === "run" || id === "press") {
      textKind = id
      command.text = draft.action && draft.action.indexOf("run:") === 0 ? draft.action.slice(4) : ""
      go("text")
    } else finish(id)
  }

  function finish(action) {
    amend({ action: action })
    keys.save(draft, former)
    go("list")
  }

  function takeRequest() {
    if (!active || !keys || keys.requested === "") return
    var action = keys.requested
    keys.requested = ""
    begin(null, action)
  }
  onActiveChanged: {
    if (!active) list.reset()
    else {
      service.compositor.look()
      takeRequest()
    }
  }
  onKeysChanged: takeRequest()
  Component.onCompleted: if (active) {
    service.compositor.look()
    takeRequest()
  }

  readonly property Component headerActions: Component {
    PanelActionButton {
      visible: root.step === "list"
      iconText: "󰐕"
      tooltipText: root.hub.t("keys.new") + " (Ctrl+N)"
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      onClicked: root.begin(null, "")
    }
  }

  spacing: Style.space(8)

  SearchList {
    id: list
    visible: root.step === "list"
    width: parent.width
    hub: root.hub
    placeholder: root.hub.t("keys.search")
    emptyText: root.hub.t("keys.empty")
    rows: (root.keys ? root.keys.list : []).filter(function(entry) {
      return Search.matches(list.query, root.keys.label(entry) + " " + root.service.actionName(entry.action))
    })

    delegate: ListRow {
      searchList: list
      readonly property var found: row ? Actions.find(row.action) : null
      readonly property var others: row && !row.replace ? root.keys.users(row) : []
      glyph: found ? found.glyph : "󰋗"
      title: row ? root.keys.label(row) : ""
      subtitle: !row ? "" : others.length > 0 ? root.hub.t("keys.alsoUsed").arg(others.join(", ")) : root.service.actionName(row.action)
      faded: !!row && root.service.action(row.action) === null
    }

    onActivated: function(row) {
      arm(row, [{ id: "action", text: root.hub.t("keys.changeAction") }, { id: "key", text: root.hub.t("keys.changeKey") },
        { id: "remove", text: root.hub.t("common.delete"), urgent: true }])
    }
    onRemoveRequested: function(row) {
      arm(row, [{ id: "remove", text: root.hub.t("common.delete"), urgent: true }, { id: "cancel", text: root.hub.t("common.cancel") }])
    }
    onActionChosen: function(row, action) {
      if (action === "remove") root.keys.remove(row.name)
      else if (action === "key") root.begin(row, row.action)
      else if (action === "action") {
        root.draft = { trigger: row.trigger, label: row.label, code: row.code, replace: row.replace, action: row.action }
        root.former = row.name
        choices.reset()
        root.go("action")
      }
    }
    onShortcut: function(event) {
      if (event.key !== Qt.Key_N) return
      root.begin(null, "")
      event.accepted = true
    }
  }

  PlainLabel {
    hub: root.hub
    dimmed: true
    visible: root.step === "key" && !!root.draft.action
    width: parent.width
    wrapMode: Text.WordWrap
    text: visible ? root.hub.t("keys.for").arg(root.service.actionName(root.draft.action)) : ""
  }
  KeyCapture {
    id: capture
    hub: root.hub
    visible: root.step === "key"
    onCaptured: function(found) { root.picked(found) }
  }
  PlainLabel {
    hub: root.hub
    dimmed: true
    visible: root.step === "key"
    width: parent.width
    wrapMode: Text.WordWrap
    font.pixelSize: Style.font.caption
    text: root.hub.t("keys.hint")
  }

  PlainLabel {
    hub: root.hub
    visible: root.step === "taken"
    width: parent.width
    wrapMode: Text.WordWrap
    text: visible ? root.hub.t("keys.taken").arg(root.keys.label(root.draft)).arg(root.takenBy.join(", ")) : ""
  }
  Row {
    visible: root.step === "taken"
    anchors.right: parent.right
    spacing: Style.space(6)

    Button {
      text: root.hub.t("keys.other")
      bordered: true
      focusable: true
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      onClicked: root.go("key")
    }
    Button {
      id: replaceButton
      text: root.hub.t("keys.replace")
      bordered: true
      focusable: true
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      onClicked: {
        root.amend({ replace: true })
        root.settle()
      }
    }
  }

  SearchList {
    id: choices
    visible: root.step === "action"
    width: parent.width
    hub: root.hub
    placeholder: root.hub.t("keys.searchActions")
    rows: !root.service || !visible ? [] : [
      { key: "run", glyph: "󰆍", name: root.hub.t("keys.run") }, { key: "press", glyph: "󰌌", name: root.hub.t("keys.press") }
    ].concat(Actions.choices(root.service.toolEnabled).map(function(action) {
      return { key: action.id, glyph: action.glyph, name: (action.page ? root.hub.t("keys.page") : "%1").arg(root.hub.t(action.key)) }
    })).filter(function(row) { return Search.matches(choices.query, row.name) })

    delegate: ListRow {
      searchList: choices
      glyph: row ? row.glyph : ""
      title: row ? row.name : ""
    }
    onActivated: function(row) { root.chosen(row.key) }
  }

  KeyCapture {
    id: sender
    hub: root.hub
    forTrigger: false
    visible: root.step === "text" && root.textKind === "press"
    onCaptured: function(found) { root.finish("press:" + found.trigger) }
  }
  Column {
    visible: root.step === "text" && root.textKind === "run"
    width: parent.width
    spacing: Style.space(8)

    TextField {
      id: command
      width: parent.width
      foreground: root.hub.fg
      font.family: root.hub.fontFamily
      placeholderText: root.hub.t("keys.command")
      maximumLength: 1900
      onAccepted: if (text.trim() !== "") root.finish("run:" + text.trim())
    }
    Button {
      anchors.right: parent.right
      text: root.hub.t("common.save")
      enabled: command.text.trim() !== ""
      opacity: enabled ? 1 : 0.5
      bordered: true
      focusable: true
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      onClicked: command.accepted()
    }
  }
}
