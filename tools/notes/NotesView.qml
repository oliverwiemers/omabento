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

  readonly property var notes: service ? service.notes : null
  readonly property bool editing: !!notes && notes.current !== ""
  readonly property Item focusItem: editing ? textBox.area : list.focusItem
  readonly property string status: editing ? "" : notes && notes.list.length > 0 ? hub.number(notes.list.length) : ""
  property real now: Date.now()

  function show() {
    textBox.load(notes.text)
    Qt.callLater(hub.focusPage)
  }

  function openNote(row) {
    // More than the shell should hold; an editor can.
    if (row.long) {
      edit(row.file)
      return
    }
    notes.openNote(row.file)
    show()
  }
  function newNote() { notes.newNote(); show() }

  function back() {
    if (!editing) return false
    notes.closeNote()
    Qt.callLater(hub.focusPage)
    return true
  }

  function openInEditor() {
    var file = notes.current
    notes.flush()
    notes.whenSaved(function() { root.edit(file) })
  }
  function edit(file) {
    var path = notes.folder + "/" + file
    service.closeThen(function() { root.service.run(["omarchy-launch-editor", path]) })
  }

  onActiveChanged: {
    if (!notes) return
    now = Date.now()
    if (active) notes.refresh()
    else {
      notes.flush()
      list.reset()
    }
  }
  Component.onCompleted: {
    if (!notes) return
    notes.refresh()
    if (editing) show()
  }
  readonly property bool unfinished: editing
  // Left for another tool: what was being written is saved and put away.
  Component.onDestruction: if (editing && active) notes.closeNote()

  // The file changed under an open note, in an editor say.
  Connections {
    target: root.notes
    function onTextChanged() {
      if (root.editing && !root.notes.dirty && root.notes.text !== textBox.text) textBox.load(root.notes.text)
    }
  }

  readonly property Component headerActions: Component {
    Row {
      spacing: Style.space(4)

      PanelActionButton {
        visible: root.editing
        iconText: "󰏌"
        tooltipText: root.hub.t("notes.openInEditor")
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.openInEditor()
      }
      PanelActionButton {
        iconText: "󰐕"
        tooltipText: root.hub.t("notes.new") + " (Ctrl+N)"
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.newNote()
      }
    }
  }

  spacing: Style.space(8)

  SearchList {
    id: list
    visible: !root.editing
    width: parent.width
    hub: root.hub
    placeholder: root.hub.t("notes.search")
    emptyText: root.hub.t("notes.empty")
    rows: (root.notes ? root.notes.list : []).filter(function(note) {
      return Search.matches(list.query, note.title + " " + note.excerpt)
    })

    delegate: ListRow {
      searchList: list
      title: !row ? "" : row.title !== "" ? row.title : root.hub.t("notes.untitled")
      subtitle: !row ? "" : row.excerpt !== "" ? row.excerpt : row.file
      trailingSubtitle: row ? root.hub.ago(row.modified * 1000, root.now) : ""
    }

    onActivated: function(row) { root.openNote(row) }
    onRemoveRequested: function(row) {
      arm(row, [{ id: "remove", text: root.hub.t("notes.trash"), urgent: true }, { id: "cancel", text: root.hub.t("common.cancel") }])
    }
    onActionChosen: function(row, action) { if (action === "remove") root.notes.remove(row.file) }
    onShortcut: function(event) {
      if (event.key !== Qt.Key_N) return
      root.newNote()
      event.accepted = true
    }
  }

  TextBox {
    id: textBox
    visible: root.editing
    hub: root.hub
    width: parent.width
    height: Style.space(340)
    placeholderText: root.hub.t("notes.write")
    onEdited: root.notes.edit(text)
    area.Keys.onPressed: function(event) {
      if (event.key === Qt.Key_N && (event.modifiers & Qt.ControlModifier)) {
        root.newNote()
        event.accepted = true
      }
    }
  }

  PlainLabel {
    hub: root.hub
    dimmed: true
    visible: root.editing
    width: parent.width
    font.pixelSize: Style.font.caption
    elide: Text.ElideMiddle
    text: root.editing ? (root.notes.dirty ? root.hub.t("notes.saving") : root.service.shortPath(root.notes.folder + "/" + root.notes.current)) : ""
  }
}
