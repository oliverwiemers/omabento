import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A search field over a list, both worked from the field: typing filters, Up
// and Down move the cursor, Enter opens the row or arms it.
//
// An armed row shows its actions, and only a second press runs one, so
// nothing ends or disappears on one stray Enter. Left and Right choose.
//
// `rows` are plain objects with a `key`. A row that stays keeps its delegate,
// so the list holds still while its numbers change. The cursor follows its
// row, not its place.
Column {
  id: root

  required property var hub
  property var rows: []
  property string placeholder: ""
  property string emptyText: ""
  property int maximumHeight: Style.space(380)
  property alias query: field.text
  property alias delegate: list.delegate
  readonly property alias focusItem: field
  readonly property alias dragSource: dragSource

  property string cursorKey: ""
  // Until someone moves the cursor it stays on the first row, whichever row
  // that is; from then on it follows its row.
  property bool steered: false
  property string armedKey: ""
  property var armedActions: []
  property int actionIndex: 0
  readonly property bool armed: armedKey !== ""
  readonly property var rowsByKey: {
    var map = ({})
    for (var i = 0; i < rows.length; i++) map[rows[i].key] = rows[i]
    return map
  }

  // Enter or a click on a row that isn't armed.
  signal activated(var row)
  // Delete on a row, while there is nothing in the field to delete.
  signal removeRequested(var row)
  signal actionChosen(var row, string action)
  // What a row carries was dragged out of the list and, if taken, dropped.
  signal carried(var items, bool taken)
  // A key with Ctrl held, for the page's own shortcuts.
  signal shortcut(var event)

  function cursorIndex() {
    for (var i = 0; i < rows.length; i++) if (rows[i].key === cursorKey) return i
    return -1
  }

  // actions: [{ id, text, urgent }]
  function arm(row, actions) {
    steered = true
    cursorKey = row.key
    armedActions = actions
    actionIndex = 0
    armedKey = row.key
    Qt.callLater(reveal)
  }

  function disarm() {
    armedKey = ""
    armedActions = []
  }

  function choose(index) {
    var row = rowsByKey[armedKey]
    var action = armedActions[index]
    disarm()
    if (row && action) actionChosen(row, action.id)
  }

  function step(delta) {
    if (rows.length === 0) return
    steered = true
    var index = cursorIndex()
    disarm()
    index = index < 0 ? 0 : Math.max(0, Math.min(rows.length - 1, index + delta))
    cursorKey = rows[index].key
    reveal()
  }

  function reveal() {
    gate.reset()
    var index = cursorIndex()
    if (index >= 0) list.positionViewAtIndex(index, ListView.Contain)
  }

  function press(row) {
    if (!row) return
    if (armedKey === row.key) choose(actionIndex)
    else {
      disarm()
      steered = true
      cursorKey = row.key
      activated(row)
    }
  }

  function reset() {
    field.text = ""
    disarm()
    toTop()
  }

  function toTop() {
    steered = false
    cursorKey = rows.length > 0 ? rows[0].key : ""
    list.positionViewAtBeginning()
  }

  function handleKey(event) {
    if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) step(event.key === Qt.Key_Down ? 1 : -1)
    else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp) step(event.key === Qt.Key_PageDown ? 8 : -8)
    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) press(rowsByKey[cursorKey])
    else if (event.key === Qt.Key_Escape && armed) disarm()
    else if (event.key === Qt.Key_Escape && field.text !== "") field.text = ""
    else if (event.key === Qt.Key_Delete && field.cursorPosition === field.length && rowsByKey[cursorKey]) removeRequested(rowsByKey[cursorKey])
    else if (armed && (event.key === Qt.Key_Left || event.key === Qt.Key_Right || event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
      var forward = event.key === Qt.Key_Tab || event.key === (Commons.I18n.rightToLeft ? Qt.Key_Left : Qt.Key_Right)
      actionIndex = (actionIndex + (forward ? 1 : armedActions.length - 1)) % armedActions.length
    } else if (event.modifiers & Qt.ControlModifier) {
      event.accepted = false
      shortcut(event)
      return
    } else {
      event.accepted = false
      return
    }
    event.accepted = true
  }

  // Keep the delegates of the rows that stay.
  function sync() {
    for (var i = model.count - 1; i >= 0; i--)
      if (rowsByKey[model.get(i).rowKey] === undefined) model.remove(i)
    for (var index = 0; index < rows.length; index++) {
      var at = index
      while (at < model.count && model.get(at).rowKey !== rows[index].key) at++
      if (at === model.count) model.insert(index, { rowKey: rows[index].key })
      else if (at !== index) model.move(at, index, 1)
    }
    if (armed && !rowsByKey[armedKey]) disarm()
    if (!steered || rowsByKey[cursorKey] === undefined) cursorKey = rows.length > 0 ? rows[0].key : ""
  }

  onRowsByKeyChanged: sync()
  Component.onCompleted: sync()

  spacing: Style.space(8)

  DragSource {
    id: dragSource
    hub: root.hub
    onFinished: function(items, taken) { root.carried(items, taken) }
  }

  TextField {
    id: field
    width: parent.width
    foreground: root.hub.fg
    placeholderText: root.placeholder
    font.family: root.hub.fontFamily
    maximumLength: 200
    Keys.priority: Keys.BeforeItem
    Keys.onPressed: function(event) { root.handleKey(event) }
    onTextEdited: {
      root.disarm()
      // The best match is the first row, not the one the cursor was on.
      Qt.callLater(root.toTop)
    }
  }

  ListView {
    id: list
    width: parent.width
    height: Math.min(contentHeight, root.maximumHeight)
    visible: count > 0
    clip: true
    spacing: Style.space(2)
    boundsBehavior: Flickable.StopAtBounds
    // The wheel scrolls it; a drag would fight with a click on a row.
    interactive: false
    // Rows out of sight are light enough to be made when they are due. Made ahead,
    // Qt complains when the list goes before they are done.
    cacheBuffer: 0
    model: ListModel { id: model }

    WheelScroll { flickable: list; gate: gate }
    ScrollBar.vertical: ScrollBar { policy: list.contentHeight > list.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }
  }

  PointerMoveGate { id: gate; referenceItem: root }

  function pointed(item, mouse, key) {
    if (!gate.moved(item, mouse) || armed) return
    steered = true
    cursorKey = key
  }

  PlainLabel {
    hub: root.hub
    visible: list.count === 0
    dimmed: true
    width: parent.width
    topPadding: Style.space(10)
    bottomPadding: Style.space(10)
    horizontalAlignment: Text.AlignHCenter
    wrapMode: Text.WordWrap
    text: root.query.trim() !== "" ? root.hub.t("common.noMatches") : root.emptyText
  }
}
