import QtQuick
import qs.Commons
import qs.Ui
import "../../ui"
import "Model.js" as Model

Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false

  readonly property var timer: service ? service.timer : null
  readonly property bool timing: !!timer && timer.active
  // What is shown: the clock that is going, or the kind to start.
  property string chosenMode: timer ? timer.clock.mode : "timer"
  readonly property string mode: timing ? timer.clock.mode : chosenMode
  readonly property Item focusItem: !timing && mode === "timer" ? entry : null
  readonly property string status: timing && timer.clock.label !== "" ? timer.clock.label : ""
  property bool rejected: false

  onFocusItemChanged: if (hub) Qt.callLater(hub.focusPage)

  function start() {
    if (mode === "pomodoro") timer.startPomodoro()
    else if (mode === "stopwatch") timer.startStopwatch()
    else {
      var wanted = Model.parseEntry(entry.text)
      rejected = wanted.ms === 0
      if (rejected) return
      entry.text = ""
      timer.startTimer(wanted.ms, wanted.label)
    }
  }

  function activate() { if (timing) timer.toggle(); else start() }
  function remove() { if (timing) timer.stop() }
  function move(dx, dy) {
    if (timing || dx === 0) return
    var modes = ["timer", "pomodoro", "stopwatch"]
    chosenMode = modes[Math.max(0, Math.min(2, modes.indexOf(mode) + dx))]
  }
  function textKey(text) {
    if (!timing) return
    if (text === "+") timer.adjust(60000)
    else if (text === "-") timer.adjust(-60000)
    else if (text === "s") timer.stop()
    else if (text === "n") timer.skip()
  }

  readonly property Component headerActions: Component {
    PanelActionButton {
      iconText: root.timer && root.timer.settings.sound ? "󰕾" : "󰖁"
      tooltipText: root.hub.t(root.timer && root.timer.settings.sound ? "timer.soundOn" : "timer.soundOff")
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      onClicked: root.service.setValue("timer", "sound", !root.timer.settings.sound)
    }
  }

  spacing: Style.space(12)

  Row {
    id: modes
    visible: !root.timing
    width: parent.width
    spacing: Style.space(6)

    Repeater {
      model: ["timer", "pomodoro", "stopwatch"]

      Button {
        required property string modelData
        width: Math.floor((modes.width - modes.spacing * 2) / 3)
        text: root.hub.t("timer.mode." + modelData)
        bordered: true
        focusable: true
        selected: root.mode === modelData
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: {
          root.chosenMode = modelData
          Qt.callLater(root.hub.focusPage)
        }
      }
    }
  }

  // --- going ---------------------------------------------------------------

  Column {
    visible: root.timing || root.mode === "stopwatch"
    width: parent.width
    spacing: Style.space(6)

    PlainLabel {
      hub: root.hub
      dimmed: true
      visible: root.timing && root.mode === "pomodoro"
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      text: !visible ? "" : root.timer.clock.waiting ? root.hub.t("timer.ready").arg(root.timer.phaseName)
        : root.timer.phaseName + " · " + root.hub.t("timer.round").arg(root.hub.number(root.timer.clock.round)).arg(root.hub.number(root.timer.settings.rounds))
    }
    PlainLabel {
      hub: root.hub
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      text: root.timing ? root.timer.readout : "0:00"
      font.pixelSize: Math.round(Style.font.displayLarge * 1.9)
      opacity: root.timing && !root.timer.running ? 0.55 : 1
    }
    Rectangle {
      visible: root.timing && root.mode !== "stopwatch"
      width: parent.width
      height: Style.space(4)
      radius: Style.cornerRadius > 0 ? height / 2 : 0
      color: Style.normalFillFor(root.hub.fg, root.hub.accent)

      Rectangle {
        width: Math.round(parent.width * (root.timing ? 1 - root.timer.progress : 0))
        height: parent.height
        radius: parent.radius
        color: root.hub.accent
      }
    }
  }

  Row {
    visible: root.timing
    anchors.horizontalCenter: parent.horizontalCenter
    spacing: Style.space(6)

    Button {
      text: root.hub.t(root.timing && root.timer.running ? "timer.pause" : root.timing && root.timer.clock.waiting ? "timer.start" : "timer.resume")
      iconText: root.timing && root.timer.running ? "󰏤" : "󰐊"
      tooltipText: root.hub.t("timer.keySpace")
      bordered: true
      focusable: true
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      onClicked: root.timer.toggle()
    }
    Button {
      visible: root.mode !== "stopwatch"
      height: stopButton.height
      text: "+1"
      tooltipText: root.hub.t("timer.addMinute")
      bordered: true
      focusable: true
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      onClicked: root.timer.adjust(60000)
    }
    Button {
      visible: root.mode === "pomodoro"
      text: root.hub.t("timer.skip")
      iconText: "󰒭"
      tooltipText: "N"
      bordered: true
      focusable: true
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      onClicked: root.timer.skip()
    }
    Button {
      id: stopButton
      text: root.hub.t("timer.stop")
      iconText: "󰓛"
      tooltipText: "S"
      bordered: true
      focusable: true
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      onClicked: root.timer.stop()
    }
  }

  // --- to start ------------------------------------------------------------

  TextField {
    id: entry
    visible: !root.timing && root.mode === "timer"
    width: parent.width
    foreground: root.hub.fg
    font.family: root.hub.fontFamily
    placeholderText: root.hub.t("timer.placeholder")
    maximumLength: 200
    onTextEdited: root.rejected = false
    onAccepted: root.start()
  }

  PlainLabel {
    hub: root.hub
    visible: entry.visible && root.rejected
    width: parent.width
    wrapMode: Text.WordWrap
    text: root.hub.t("timer.rejected")
    color: root.hub.urgent
    font.pixelSize: Style.font.bodySmall
  }

  Row {
    id: presets
    visible: entry.visible
    width: parent.width
    spacing: Style.space(6)

    Repeater {
      model: [1, 5, 10, 15, 30, 60]

      Button {
        required property int modelData
        width: Math.floor((presets.width - presets.spacing * 5) / 6)
        text: root.hub.number(modelData)
        tooltipText: root.hub.tn("timer.minutes", modelData).arg(root.hub.number(modelData))
        bordered: true
        focusable: true
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.timer.startTimer(modelData * 60000, entry.text.trim())
      }
    }
  }

  Row {
    id: lengths
    visible: !root.timing && root.mode === "pomodoro"
    width: parent.width
    spacing: Style.space(6)

    Repeater {
      model: [
        { key: "workMinutes", to: 180 }, { key: "breakMinutes", to: 60 },
        { key: "longBreakMinutes", to: 120 }, { key: "rounds", to: 12 }
      ]

      NumberField {
        required property var modelData
        fieldWidth: Math.floor((lengths.width - lengths.spacing * 3) / 4)
        label: root.hub.t("timer." + modelData.key)
        from: 1
        to: modelData.to
        value: root.timer ? root.timer.settings[modelData.key] : 1
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onModified: function(value) { root.service.setValue("timer", modelData.key, value) }
      }
    }
  }

  Button {
    visible: !root.timing
    anchors.horizontalCenter: parent.horizontalCenter
    text: root.hub.t("timer.start")
    iconText: "󰐊"
    bordered: true
    focusable: true
    foreground: root.hub.fg
    fontFamily: root.hub.fontFamily
    onClicked: root.start()
  }
}
