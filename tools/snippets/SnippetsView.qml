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

  readonly property var snippets: service ? service.snippets : null
  property bool editing: false
  property string editedId: ""
  readonly property Item focusItem: editing ? nameField : list.focusItem
  readonly property string status: !editing && snippets && snippets.list.length > 0 ? hub.number(snippets.list.length) : ""

  function edit(snippet) {
    editedId = snippet ? snippet.id : ""
    nameField.text = snippet ? snippet.name : ""
    shortField.text = snippet && snippet.abbreviation ? snippet.abbreviation : ""
    textBox.load(snippet ? snippet.text : "")
    editing = true
    Qt.callLater(hub.focusPage)
  }

  function save() {
    if (shortField.problem !== "") return
    if (!snippets.save(editedId, nameField.text, textBox.text, shortField.text)) return
    back()
  }

  function back() {
    if (!editing) return false
    editing = false
    Qt.callLater(hub.focusPage)
    return true
  }

  function use(snippet) {
    var tool = snippets
    service.closeThen(function() { tool.paste(snippet) })
  }

  readonly property bool unfinished: editing
  onActiveChanged: {
    if (!active) list.reset()
    else if (snippets && snippets.typing) snippets.look()
  }
  Component.onCompleted: if (active && snippets && snippets.typing) snippets.look()

  readonly property Component headerActions: Component {
    PanelActionButton {
      visible: !root.editing
      iconText: "󰐕"
      tooltipText: root.hub.t("snippets.new") + " (Ctrl+N)"
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      onClicked: root.edit(null)
    }
  }

  spacing: Style.space(8)

  PlainLabel {
    hub: root.hub
    visible: !!root.snippets && root.snippets.broken
    width: parent.width
    wrapMode: Text.WordWrap
    color: root.hub.urgent
    font.pixelSize: Style.font.bodySmall
    text: visible ? root.hub.t("settings.broken").arg(root.service.shortPath(root.snippets.path)) : ""
  }

  SearchList {
    id: list
    visible: !root.editing
    width: parent.width
    hub: root.hub
    placeholder: root.hub.t("snippets.search")
    emptyText: root.hub.t("snippets.empty")
    rows: (root.snippets ? root.snippets.list : []).filter(function(entry) {
      return Search.matches(list.query, entry.name + " " + (entry.abbreviation || "") + " " + entry.text)
    }).map(function(entry) {
      return { key: entry.id, id: entry.id, name: entry.name, text: entry.text, abbreviation: entry.abbreviation || "" }
    })

    delegate: ListRow {
      searchList: list
      title: row ? row.name : ""
      trailingSubtitle: row && !hasCursor ? row.abbreviation : ""
      subtitle: row ? row.text.replace(/\s+/g, " ").trim().slice(0, 200) : ""

      PanelActionButton {
        visible: parent.hasCursor && !parent.armed
        anchors.right: parent.right
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        iconText: "󰏫"
        tooltipText: root.hub.t("common.edit") + " (Ctrl+E)"
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.edit(parent.row)
      }
    }

    onActivated: function(row) { root.use(row) }
    onRemoveRequested: function(row) {
      arm(row, [{ id: "remove", text: root.hub.t("common.delete"), urgent: true }, { id: "cancel", text: root.hub.t("common.cancel") }])
    }
    onActionChosen: function(row, action) { if (action === "remove") root.snippets.remove(row.id) }
    onShortcut: function(event) {
      var row = rowsByKey[cursorKey]
      if (event.key === Qt.Key_N) root.edit(null)
      else if (event.key === Qt.Key_E && row) root.edit(row)
      else return
      event.accepted = true
    }
  }

  PanelSeparator { visible: !root.editing; foreground: root.hub.fg }
  SwitchRow {
    hub: root.hub
    visible: !root.editing
    title: root.hub.t("snippets.typing")
    about: root.hub.t("snippets.typingAbout")
    checked: !!root.snippets && root.snippets.typing
    onToggled: root.snippets.setTyping(!root.snippets.typing)
  }
  Column {
    id: espanso
    readonly property var about: root.snippets ? root.snippets.espanso : null
    readonly property string condition: !about ? "" : about.state
    // It reads keys, not letters, and takes them for an American keyboard's.
    // Its settings are there once it has run.
    readonly property bool wrongLayout: condition === "running" && about.layout !== "" && about.layout !== "us" && !about.layoutSet
    visible: !root.editing && !!root.snippets && root.snippets.typing && (note.text !== "" || wrongLayout)
    width: parent.width
    spacing: Style.space(8)

    PlainLabel {
      id: note
      hub: root.hub
      visible: text !== ""
      width: parent.width
      wrapMode: Text.WordWrap
      font.pixelSize: Style.font.bodySmall
      color: root.snippets && root.snippets.taken ? root.hub.urgent : root.hub.fg
      text: !root.snippets ? "" : root.snippets.taken ? root.hub.t("snippets.espansoTaken").arg(root.service.shortPath(root.snippets.matches))
        : espanso.condition === "missing" ? root.hub.t("snippets.espansoMissing")
        : espanso.condition === "stopped" ? root.hub.t("snippets.espansoStopped") : ""
    }
    PlainLabel {
      hub: root.hub
      visible: espanso.wrongLayout
      width: parent.width
      wrapMode: Text.WordWrap
      font.pixelSize: Style.font.bodySmall
      text: visible ? root.hub.t("snippets.espansoLayout")
        .arg("keyboard_layout: { layout: " + espanso.about.layout + " }")
        .arg(root.service.shortPath(root.snippets.espansoFolder + "/config/default.yml")) : ""
    }
    Row {
      anchors.right: parent.right
      spacing: Style.space(6)

      component Step: Button {
        bordered: true
        focusable: true
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        fontSize: Style.font.bodySmall
      }
      Step {
        visible: espanso.condition === "missing"
        text: root.hub.t("common.install")
        onClicked: root.service.install("yay -S --needed espanso-wayland")
      }
      Step {
        visible: espanso.wrongLayout
        text: root.hub.t("snippets.espansoSettings")
        onClicked: {
          var path = root.snippets.espansoFolder + "/config/default.yml"
          root.service.closeThen(function() { root.service.run(["omarchy-launch-editor", path]) })
        }
      }
      Step {
        visible: espanso.condition === "stopped"
        text: root.hub.t("snippets.espansoStart")
        onClicked: root.snippets.start()
      }
    }
  }

  Column {
    visible: root.editing
    width: parent.width
    spacing: Style.space(8)

    function key(event) {
      if (!(event.modifiers & Qt.ControlModifier)) return
      if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_S) {
        root.save()
        event.accepted = true
      }
    }
    Keys.onPressed: function(event) { key(event) }

    TextField {
      id: nameField
      width: parent.width
      foreground: root.hub.fg
      font.family: root.hub.fontFamily
      placeholderText: root.hub.t("snippets.name")
      maximumLength: 120
      onAccepted: nextItem.forceActiveFocus()
      // Tab writes a tab in the text, so the way there leads past the rest.
      readonly property Item nextItem: shortField.visible ? shortField : textBox.area
      KeyNavigation.tab: nextItem
    }
    TextField {
      id: shortField
      // Why it can't be this, or "".
      readonly property string problem: {
        var given = text.trim()
        var other = given !== "" && root.snippets ? Model.abbreviated(root.snippets.list, given, root.editedId) : null
        return given !== "" && !Model.isAbbreviation(given) ? root.hub.t("snippets.abbreviationWrong")
          : other ? root.hub.t("snippets.abbreviationTaken").arg(other.name) : ""
      }
      visible: text !== "" || (!!root.snippets && root.snippets.typing)
      width: parent.width
      foreground: root.hub.fg
      font.family: root.hub.fontFamily
      placeholderText: root.hub.t("snippets.abbreviation")
      maximumLength: 40
      onAccepted: textBox.area.forceActiveFocus()
      KeyNavigation.tab: textBox.area
    }
    PlainLabel {
      hub: root.hub
      visible: text !== ""
      width: parent.width
      wrapMode: Text.WordWrap
      color: root.hub.urgent
      font.pixelSize: Style.font.caption
      text: shortField.problem
    }
    TextBox {
      id: textBox
      hub: root.hub
      limit: Model.MAX_TEXT
      width: parent.width
      height: Style.space(180)
      placeholderText: root.hub.t("snippets.text")
      area.Keys.priority: Keys.BeforeItem
      area.Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Backtab) {
          (shortField.visible ? shortField : nameField).forceActiveFocus(Qt.BacktabFocusReason)
          event.accepted = true
        } else parent.key(event)
      }
    }
    PlainLabel {
      hub: root.hub
      dimmed: true
      width: parent.width
      wrapMode: Text.WordWrap
      font.pixelSize: Style.font.caption
      text: root.hub.t("snippets.placeholders").arg("{date} {time} {datetime} {clipboard} {date:yyyy-MM-dd}")
    }
    Row {
      anchors.right: parent.right
      spacing: Style.space(6)

      Button {
        text: root.hub.t("common.cancel")
        bordered: true
        focusable: true
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.back()
      }
      Button {
        text: root.hub.t("common.save")
        tooltipText: "Ctrl+S"
        enabled: textBox.text.trim() !== "" && shortField.problem === ""
        opacity: enabled ? 1 : 0.5
        bordered: true
        focusable: true
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.save()
      }
    }
  }
}
