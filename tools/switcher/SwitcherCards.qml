import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../../core/Binds.js" as Binds
import "Model.js" as Model
import "../../ui"

// Every window as a card, in the middle of all of `width` and `height`.
Look {
  id: root

  required property var windows
  property int index: 0
  property bool shown: false
  // Off where there is nothing to capture, as in the tests.
  property bool pictures: true

  readonly property int gap: Style.space(12)
  readonly property int foot: Style.space(34)
  readonly property int edge: Style.space(16)
  readonly property var plan: Model.layout(windows, width * 0.88 - edge * 2, height * 0.84 - edge * 2, gap, Math.min(Style.space(190), height * 0.3), foot)

  // The key that opened this goes on as well: Hyprland leaves it to us now.
  function opener(found) { return !!service.keys && service.keys.isFor("switcher", found) }

  signal stepped(int delta)
  signal pointed(int index)
  signal chosen(int index)
  signal closeAsked(int index)
  signal cancelled()
  // A modifier came up; `modifiers` are those still down.
  signal lifted(int modifiers)

  focus: true
  Keys.onPressed: function(event) {
    var back = event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier)
    event.accepted = true
    if (event.key === Qt.Key_Escape) cancelled()
    else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) stepped(back ? -1 : 1)
    else if (event.key === Qt.Key_Right || event.key === Qt.Key_Left) stepped((event.key === Qt.Key_Right) === !Commons.I18n.rightToLeft ? 1 : -1)
    else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) pointed(Model.vertical(plan, index, event.key === Qt.Key_Down ? 1 : -1, gap))
    else if (event.isAutoRepeat) return
    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) chosen(index)
    else if (event.key === Qt.Key_Delete || event.key === Qt.Key_W) closeAsked(index)
    else {
      var code = event.nativeScanCode
      if (opener(Binds.fromKey(event.key, event.modifiers, code, false))) stepped(1)
      else if (back && opener(Binds.fromKey(event.key, event.modifiers & ~Qt.ShiftModifier, code, false))) stepped(-1)
      else event.accepted = false
    }
  }
  Keys.onReleased: function(event) {
    if (event.key === Qt.Key_Alt || event.key === Qt.Key_Meta || event.key === Qt.Key_Super_L || event.key === Qt.Key_Super_R || event.key === Qt.Key_Control)
      lifted(event.modifiers)
  }

  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    onPressed: function(mouse) {
      if (mouse.button !== Qt.LeftButton && root.opener(Binds.fromButton(mouse.button, mouse.modifiers))) root.stepped(1)
      else root.cancelled()
    }
  }
  PointerMoveGate { id: gate; referenceItem: root }

  BorderSurface {
    anchors.centerIn: parent
    width: rows.width + root.edge * 2
    height: rows.height + root.edge * 2
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Math.max(1, Style.space(2)))
    radius: Style.cornerRadius
    opacity: root.shown ? 1 : 0
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.MiddleButton }

    Column {
      id: rows
      anchors.centerIn: parent
      spacing: root.gap

      Repeater {
        model: root.plan.rows

        Row {
          id: line
          required property var modelData
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: root.gap

          Repeater {
            model: line.modelData

            CursorSurface {
              id: card
              required property int modelData
              readonly property var entry: root.windows[modelData] || null
              readonly property bool aimed: root.index === modelData

              width: root.plan.widths[modelData] || 0
              height: root.plan.height + root.foot
              foreground: root.fg
              bordered: true
              hasCursor: aimed

              Item {
                id: frame
                readonly property bool pictured: !!picture.item && picture.item.hasContent
                x: Style.space(6)
                y: Style.space(6)
                width: parent.width - Style.space(12)
                height: root.plan.height - Style.space(6)

                PlainLabel {
                  hub: root
                  dimmed: true
                  anchors.centerIn: parent
                  visible: !frame.pictured && large.status !== Image.Ready
                  text: "󰖲"
                  font.pixelSize: Style.space(32)
                }
                Image {
                  id: large
                  anchors.centerIn: parent
                  visible: !frame.pictured
                  width: Math.min(Style.space(48), parent.height * 0.6)
                  height: width
                  sourceSize: Qt.size(96, 96)
                  source: !frame.pictured && card.entry ? root.service.programIcon(card.entry.appId) : ""
                }
                Loader {
                  id: picture
                  anchors.centerIn: parent
                  Component.onCompleted: if (root.pictures && card.entry) setSource(Qt.resolvedUrl("WindowPicture.qml"), {
                    address: card.entry.address, constraintSize: Qt.binding(function() { return Qt.size(frame.width, frame.height) })
                  })
                }
              }

              Image {
                id: icon
                anchors.left: parent.left
                anchors.leftMargin: Style.space(8)
                anchors.verticalCenter: name.verticalCenter
                width: Style.space(16)
                height: width
                sourceSize: Qt.size(32, 32)
                visible: status === Image.Ready
                source: card.entry ? root.service.programIcon(card.entry.appId) : ""
              }
              PlainLabel {
                id: name
                hub: root
                anchors.left: icon.visible ? icon.right : parent.left
                anchors.leftMargin: Style.space(8)
                anchors.right: parent.right
                anchors.rightMargin: Style.space(8)
                anchors.bottom: parent.bottom
                height: root.foot - Style.space(4)
                verticalAlignment: Text.AlignVCenter
                color: card.aimed ? root.accent : root.fg
                text: card.entry ? (card.entry.minimized ? "󰖰 " : "") + (card.entry.title || root.service.programName(card.entry.appId)) : ""
                font.pixelSize: Style.font.bodySmall
              }

              MouseArea {
                id: pointer
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                onPositionChanged: function(mouse) { if (gate.moved(pointer, mouse)) root.pointed(card.modelData) }
                onClicked: function(mouse) {
                  if (mouse.button === Qt.MiddleButton) root.closeAsked(card.modelData)
                  else root.chosen(card.modelData)
                }
              }
            }
          }
        }
      }
    }
  }
}
