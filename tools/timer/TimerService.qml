import QtQuick
import Quickshell
import "../../core"
import "../../core/Config.js" as Config
import "Model.js" as Model

// Keeps the clock while the panel is closed, saves it for the next start of
// the shell, and says when it is up. It ticks only while the clock runs.
Item {
  id: root

  required property var service

  property var clock: Model.idle()
  property real now: Date.now()
  readonly property var settings: Config.timerSettings(service.config)

  readonly property bool active: clock.status !== "idle"
  readonly property bool running: clock.status === "running"
  readonly property string readout: Model.readout(clock, now)
  readonly property real progress: Model.progress(clock, now)
  readonly property string phaseName: clock.mode === "pomodoro" && active
    ? service.t("timer.phase." + clock.phase) : service.t("timer.mode." + clock.mode)
  readonly property string summary: phaseName + " · " + readout + (clock.label !== "" ? " · " + clock.label : "")

  function set(next) {
    now = Date.now()
    clock = next
    store.write(JSON.stringify(next) + "\n")
    schedule()
  }

  function schedule() {
    tick.stop()
    if (!running) return
    // A little past the second, so it never shows the one before.
    tick.interval = Math.max(20, Model.untilNextSecond(clock, now) + 5)
    tick.start()
  }

  function startTimer(ms, label) { set(Model.startTimer(Date.now(), ms, label)) }
  function startPomodoro() { set(Model.startPomodoro(Date.now(), settings)) }
  function startStopwatch() { set(Model.startStopwatch(Date.now())) }
  function toggle() { if (active) set(Model.toggle(clock, Date.now())) }
  function adjust(ms) { if (active) set(Model.adjust(clock, Date.now(), ms)) }
  function skip() { if (active) set(Model.skip(clock, Date.now(), settings)) }
  function stop() { if (active) set(Model.idle(clock.mode)) }

  function check() {
    now = Date.now()
    var before = clock
    var step = Model.advance(before, now, settings)
    if (step.event === "") {
      schedule()
      return
    }
    set(step.clock)
    announce(step.event, before)
  }

  function announce(event, before) {
    // Starting with the length, the text can't be taken for an option.
    var length = Model.format(before.totalMs, true)
    if (event === "timer")
      service.notify("󰔛", service.t("timer.done"), length + (before.label !== "" ? " · " + before.label : ""), true)
    else
      service.notify("󰔛", service.t(event === "work" ? "timer.workDone" : "timer.breakDone"),
                     service.t(event === "work" ? "timer.workDoneBody" : "timer.breakDoneBody"), false)
    if (settings.sound) service.run(["pw-play", "/usr/share/sounds/freedesktop/stereo/"
      + (event === "timer" ? "alarm-clock-elapsed.oga" : "complete.oga")])
  }

  // What `omabento timer ...` asks for.
  function command(name, argument) {
    if (name === "start") {
      var entry = Model.parseEntry(argument)
      if (entry.ms === 0) return "error: not a length of time: " + argument
      startTimer(entry.ms, entry.label)
    } else if (name === "pomodoro") startPomodoro()
    else if (name === "stopwatch") startStopwatch()
    else if (name === "toggle") toggle()
    else if (name === "pause") { if (running) toggle() }
    else if (name === "resume") { if (active && !running) toggle() }
    else if (name === "skip") skip()
    else if (name === "stop") stop()
    else if (name !== "status") return "error: no such timer command: " + name
    return active ? summary : "idle"
  }

  StoredFile { id: store; service: root.service; folder: "state"; slot: "timer"; path: root.service.stateDir + "/timer.json" }

  Timer { id: tick; onTriggered: root.check() }

  Component.onCompleted: {
    var saved = Model.restore(store.text, Date.now())
    clock = saved.clock
    check()
  }
}
