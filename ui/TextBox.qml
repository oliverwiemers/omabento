import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Ui

// Several lines of plain text, with the kit's field chrome.
BorderSurface {
  id: root

  required property var hub
  property alias text: area.text
  property alias placeholderText: area.placeholderText
  readonly property alias area: area
  // What is pasted beyond this is cut off: with a million letters, the shell
  // would stand still.
  property int limit: 100000

  // The user changed it; assigning `text` doesn't count.
  signal edited()

  readonly property string chrome: area.activeFocus ? "focus" : area.hovered ? "hover-cursor" : "normal"

  color: Style.controlFill(area.activeFocus, area.hovered, hub.fg, hub.accent)
  borderSpec: Border.controlSpec(chrome, hub.fg, hub.accent)
  radius: Style.cornerRadius

  ScrollView {
    id: scroll
    anchors.fill: parent
    anchors.margins: Style.space(2)
    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

    TextArea {
      id: area
      textFormat: TextEdit.PlainText
      wrapMode: TextEdit.Wrap
      color: root.hub.fg
      placeholderTextColor: root.hub.dim
      selectionColor: Style.selectionFillFor(root.hub.fg, root.hub.accent)
      selectedTextColor: root.hub.fg
      font.family: root.hub.fontFamily
      font.pixelSize: Style.font.body
      leftPadding: Style.space(10)
      rightPadding: Style.space(10)
      topPadding: Style.space(8)
      bottomPadding: Style.space(8)
      background: null
      selectByMouse: true
      onTextChanged: {
        if (root.loading) return
        if (length > root.limit) remove(root.limit, length)
        else if (activeFocus) root.edited()
      }
    }
  }

  property bool loading: false

  function load(content) {
    loading = true
    area.text = content
    area.cursorPosition = area.length
    loading = false
  }
}
