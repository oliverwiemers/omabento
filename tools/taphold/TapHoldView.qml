import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui
import "../../ui"
import "Model.js" as Model

// Every key that can be two at once, what it does tapped and held, and the
// step that puts it into effect. Until then it is only a draft.
Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false

  // What is in effect, or null while nobody knows.
  property var keyd: null
  property var draft: ({})
  readonly property bool changed: keyd !== null && !Model.same(draft, keyd.rules)
  // In effect on paper only.
  readonly property bool asleep: keyd !== null && !keyd.running && Model.words(keyd.rules).length > 0
  readonly property bool usable: keyd !== null && keyd.installed && keyd.others.length === 0
  readonly property bool asking: applier.running
  readonly property bool unfinished: changed
  property var last: null

  // The part of the key under the cursor being chosen, "tap" or "hold", or "".
  property string choosing: ""
  property int cursor: 0
  property int part: 0
  property bool cursorShown: false
  readonly property string key: Model.KEYS[cursor]
  readonly property Item focusItem: choosing !== "" ? choices.focusItem : null
  readonly property string status: choosing !== "" ? keyName(key)
    : keyd !== null && keyd.running && !changed && Model.words(keyd.rules).length > 0 ? hub.t("taphold.inEffect") : ""

  function keyName(name) { return hub.t("taphold.key." + name) }
  function tapName(value) { return value === "same" ? hub.t("taphold.same") : value === "none" ? hub.t("taphold.none") : keyName(value) }
  function holdName(value) { return value === "same" ? hub.t("taphold.same") : hub.t("taphold.hold." + value) }

  function look() { if (!looker.running && !applier.running) looker.running = true }
  onActiveChanged: if (active) look(); else { choosing = ""; cursorShown = false }
  Component.onCompleted: if (active) look()

  function choose(index, which) {
    if (!usable || applier.running || Model.choices(Model.KEYS[index], which === 0 ? "tap" : "hold").length < 2) return
    cursor = index
    part = which
    choices.reset()
    choosing = which === 0 ? "tap" : "hold"
    Qt.callLater(hub.focusPage)
  }
  function chosen(value) {
    draft = Model.set(draft, key, choosing, value)
    last = null
    back()
  }
  function back() {
    if (choosing === "") return false
    choosing = ""
    Qt.callLater(hub.focusPage)
    return true
  }
  function apply(rules) {
    if (applier.running) return
    last = null
    applier.command = service.system(["keyd-apply"].concat(Model.words(rules)))
    applier.running = true
  }

  function move(dx, dy) {
    if (cursorShown) {
      cursor = Math.max(0, Math.min(Model.KEYS.length - 1, cursor + dy))
      if (dx !== 0) part = dx > 0 ? 1 : 0
    }
    cursorShown = true
  }
  function activate() {
    if (cursorShown) choose(cursor, part)
    cursorShown = true
  }
  function remove() {
    if (cursorShown && usable) draft = Model.set(draft, key, part === 0 ? "tap" : "hold", "same")
  }

  Process {
    id: looker
    command: root.service.system(["keyd"])
    stdout: StdioCollector {
      onStreamFinished: {
        var found = Model.parse(text)
        if (!found) return
        // A draft outlives the panel; without one, the page shows what is.
        if (!root.changed) root.draft = found.rules
        root.keyd = found
      }
    }
  }
  Process {
    id: applier
    stdout: StdioCollector {
      onStreamFinished: { try { root.last = JSON.parse(text) } catch (e) { root.last = { result: "failed", message: "" } } }
    }
    onExited: {
      // What was asked for is what is in effect, or still a draft.
      if (root.last && root.last.result === "ok") root.keyd = Object.assign({}, root.keyd, { rules: root.draft })
      Qt.callLater(root.look)
    }
  }

  spacing: Style.space(10)

  PointerMoveGate { id: gate; referenceItem: root }

  component Words: PlainLabel {
    hub: root.hub
    width: root.width
    wrapMode: Text.WordWrap
    font.pixelSize: Style.font.bodySmall
  }
  component Act: Button {
    bordered: true
    focusable: true
    foreground: root.hub.fg
    fontFamily: root.hub.fontFamily
  }

  Words {
    dimmed: true
    visible: root.choosing === ""
    text: root.hub.t("taphold.about")
  }
  Words {
    visible: root.keyd !== null && !root.keyd.installed
    text: root.hub.t("taphold.missing")
  }
  Act {
    visible: root.keyd !== null && !root.keyd.installed
    anchors.right: parent.right
    text: root.hub.t("common.install")
    onClicked: root.service.install("omarchy-pkg-add keyd")
  }
  Words {
    visible: root.keyd !== null && root.keyd.installed && root.keyd.others.length > 0
    text: visible ? root.hub.t("taphold.others").arg(root.keyd.others.join(", ")) : ""
  }

  Column {
    id: table
    visible: root.usable && root.choosing === ""
    width: parent.width
    readonly property real wide: Math.floor(width * 0.34)

    Row {
      Item { width: table.width - table.wide * 2; height: 1 }
      Repeater {
        model: ["taphold.tapped", "taphold.held"]
        PlainLabel {
          required property string modelData
          hub: root.hub
          dimmed: true
          width: table.wide
          leftPadding: Style.space(8)
          bottomPadding: Style.space(4)
          font.pixelSize: Style.font.caption
          text: root.hub.t(modelData)
        }
      }
    }

    Repeater {
      model: Model.KEYS

      Row {
        id: line
        required property string modelData
        required property int index
        readonly property var rule: Model.get(root.draft, modelData)

        PlainLabel {
          hub: root.hub
          width: table.width - table.wide * 2
          height: Style.space(30)
          leftPadding: Style.space(4)
          verticalAlignment: Text.AlignVCenter
          text: root.keyName(line.modelData)
        }
        Repeater {
          model: 2
          CursorSurface {
            id: cell
            required property int index
            readonly property string value: index === 0 ? line.rule.tap : line.rule.hold
            readonly property bool fixed: Model.choices(line.modelData, index === 0 ? "tap" : "hold").length < 2
            width: table.wide
            height: Style.space(30)
            foreground: root.hub.fg
            hasCursor: root.cursorShown && root.cursor === line.index && root.part === index

            PlainLabel {
              hub: root.hub
              dimmed: cell.value === "same"
              anchors.fill: parent
              leftPadding: Style.space(8)
              verticalAlignment: Text.AlignVCenter
              color: dimmed ? root.hub.dim : root.hub.accent
              text: cell.index === 0 ? root.tapName(cell.value) : root.holdName(cell.value)
            }
            MouseArea {
              id: pointer
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: cell.fixed ? Qt.ArrowCursor : Qt.PointingHandCursor
              onPositionChanged: function(mouse) {
                if (!gate.moved(pointer, mouse)) return
                root.cursor = line.index
                root.part = cell.index
                root.cursorShown = true
              }
              onClicked: if (!cell.fixed) root.choose(line.index, cell.index)
            }
          }
        }
      }
    }
  }

  SearchList {
    id: choices
    visible: root.choosing !== ""
    width: parent.width
    hub: root.hub
    placeholder: root.hub.t(root.choosing === "hold" ? "taphold.chooseHold" : "taphold.chooseTap").arg(root.keyName(root.key))
    rows: root.choosing === "" ? [] : Model.choices(root.key, root.choosing).map(function(value) {
      return { key: value, name: root.choosing === "tap" ? root.tapName(value) : root.holdName(value) }
    }).filter(function(row) { return choices.query === "" || row.name.toLowerCase().indexOf(choices.query.toLowerCase()) !== -1 })

    delegate: ListRow {
      searchList: choices
      glyph: row && row.key === Model.get(root.draft, root.key)[root.choosing] ? "󰄵" : "󰄱"
      title: row ? row.name : ""
      trailingSubtitle: row && row.key === "hyper" ? ["meta", "control", "alt", "shift"].map(function(hold) { return root.holdName(hold) }).join(" + ") : ""
    }
    onActivated: function(row) { root.chosen(row.key) }
  }

  Words {
    visible: root.choosing === "" && text !== ""
    color: root.last && root.last.result === "failed" ? root.hub.urgent : root.hub.fg
    text: applier.running ? root.hub.t("taphold.applying")
      : root.last && root.last.result === "denied" ? root.hub.t("common.denied")
      : root.last && root.last.result === "failed" ? root.hub.t("common.failed").arg(root.last.message || "keyd")
      : root.usable && root.asleep ? root.hub.t("taphold.asleep") : ""
  }
  Row {
    visible: root.usable && root.choosing === "" && !applier.running
    anchors.right: parent.right
    spacing: Style.space(6)

    Act {
      visible: !root.changed && root.usable && Model.words(root.keyd.rules).length > 0
      text: root.hub.t("taphold.removeAll")
      onClicked: {
        root.draft = ({})
        root.apply(root.draft)
      }
    }
    Act {
      visible: root.changed
      text: root.hub.t("taphold.discard")
      onClicked: {
        root.draft = root.keyd.rules
        root.last = null
      }
    }
    Act {
      visible: root.changed || root.asleep
      text: root.hub.t("taphold.apply")
      onClicked: root.apply(root.draft)
    }
  }
  Words {
    visible: root.usable && root.choosing === ""
    dimmed: true
    font.pixelSize: Style.font.caption
    text: root.hub.t("taphold.emergency")
  }
}
