.pragma library

// One clock at a time: a countdown, a pomodoro or a stopwatch. A running
// clock is held as the wall-clock moment it ends or began, not as a count of
// ticks, so it is right after a suspend and after the shell restarts.
//
//   mode    "timer" | "pomodoro" | "stopwatch"
//   status  "idle" | "running" | "paused"
//   endsAt  running countdown: when it is up
//   leftMs  paused countdown: what is left
//   since   running stopwatch: when it (last) started
//   spentMs stopwatch: time from before `since`
//   phase, round, waiting: pomodoro only. waiting marks a work phase that is
//   ready but starts on the user's word.

var MINUTE = 60000
var MAX_MS = 24 * 60 * MINUTE
// A countdown that ran out while the shell was down is still announced for
// this long; after that nobody is waiting for it.
var LATE_MS = 60 * MINUTE

function idle(mode) {
  return { mode: mode || "timer", status: "idle", label: "", totalMs: 0, endsAt: 0, leftMs: 0,
           since: 0, spentMs: 0, phase: "", round: 0, waiting: false }
}

function withChanges(clock, changes) {
  var next = {}
  for (var key in clock) next[key] = clock[key]
  for (var changed in changes) next[changed] = changes[changed]
  return next
}

// "12" minutes, "90s", "1h30m", "1h 5", "4:30", "1:00:00"; 0 when it is none.
function parseDuration(text) {
  var source = String(text || "").trim().toLowerCase().replace(",", ".")
  if (source === "") return 0
  var ms = 0

  var parts = source.match(/^(\d{1,3}):([0-5]\d)(?::([0-5]\d))?$/)
  if (parts) {
    ms = parts[3] === undefined
      ? (Number(parts[1]) * 60 + Number(parts[2])) * 1000
      : (Number(parts[1]) * 3600 + Number(parts[2]) * 60 + Number(parts[3])) * 1000
  } else if (/^\d+(\.\d+)?$/.test(source)) {
    ms = Number(source) * MINUTE
  } else {
    // A number with no unit counts only right after the hours: "1h 5".
    var rest = source
    var hours = rest.match(/^(\d+(?:\.\d+)?)\s*h(?:ours?|rs?)?\s*/)
    if (hours) rest = rest.slice(hours[0].length)
    if (hours && /^\d+$/.test(rest)) rest += "m"
    parts = rest.match(/^(?:(\d+(?:\.\d+)?)\s*m(?:in(?:utes?|s)?)?)?\s*(?:(\d+)\s*s(?:ec(?:onds?|s)?)?)?$/)
    if (!parts) return 0
    ms = (Number(hours ? hours[1] : 0) * 60 + Number(parts[1] || 0)) * MINUTE + Number(parts[2] || 0) * 1000
  }
  ms = Math.round(ms)
  return ms >= 1000 && ms <= MAX_MS ? ms : 0
}

// "10 Tea" and "1h 30m Bake": as many words as make a duration, then a name.
function parseEntry(text) {
  var words = String(text || "").trim().split(/\s+/)
  for (var count = words.length; count > 0; count--) {
    var ms = parseDuration(words.slice(0, count).join(" "))
    if (ms > 0) return { ms: ms, label: words.slice(count).join(" ") }
  }
  return { ms: 0, label: "" }
}

function startTimer(now, ms, label) {
  return withChanges(idle("timer"), {
    status: "running", label: String(label || "").slice(0, 200), totalMs: ms, endsAt: now + ms
  })
}

function startStopwatch(now) {
  return withChanges(idle("stopwatch"), { status: "running", since: now })
}

function phaseMs(phase, settings) {
  var minutes = phase === "break" ? settings.breakMinutes
    : phase === "longBreak" ? settings.longBreakMinutes : settings.workMinutes
  return minutes * MINUTE
}

function pomodoroPhase(now, phase, round, settings, running) {
  var ms = phaseMs(phase, settings)
  return withChanges(idle("pomodoro"), {
    status: running ? "running" : "paused", waiting: !running, phase: phase, round: round,
    totalMs: ms, endsAt: running ? now + ms : 0, leftMs: running ? 0 : ms
  })
}

function startPomodoro(now, settings) {
  return pomodoroPhase(now, "work", 1, settings, true)
}

function remaining(clock, now) {
  if (clock.mode === "stopwatch" || clock.status === "idle") return 0
  return Math.max(0, clock.status === "running" ? clock.endsAt - now : clock.leftMs)
}

function elapsed(clock, now) {
  if (clock.mode !== "stopwatch") return 0
  return clock.spentMs + (clock.status === "running" ? Math.max(0, now - clock.since) : 0)
}

// How far a countdown has come, 0 to 1.
function progress(clock, now) {
  if (clock.totalMs <= 0 || clock.status === "idle") return 0
  return Math.max(0, Math.min(1, 1 - remaining(clock, now) / clock.totalMs))
}

function pause(clock, now) {
  if (clock.status !== "running") return clock
  return clock.mode === "stopwatch"
    ? withChanges(clock, { status: "paused", spentMs: elapsed(clock, now), since: 0 })
    : withChanges(clock, { status: "paused", leftMs: remaining(clock, now), endsAt: 0 })
}

function resume(clock, now) {
  if (clock.status !== "paused") return clock
  return clock.mode === "stopwatch"
    ? withChanges(clock, { status: "running", since: now })
    : withChanges(clock, { status: "running", waiting: false, endsAt: now + clock.leftMs, leftMs: 0 })
}

function toggle(clock, now) {
  return clock.status === "running" ? pause(clock, now) : resume(clock, now)
}

// Adds or takes time from a countdown, never below a second.
function adjust(clock, now, ms) {
  if (clock.mode === "stopwatch" || clock.status === "idle") return clock
  var left = Math.max(1000, Math.min(MAX_MS, remaining(clock, now) + ms))
  var total = Math.max(left, clock.totalMs + ms)
  return clock.status === "running"
    ? withChanges(clock, { endsAt: now + left, totalMs: total })
    : withChanges(clock, { leftMs: left, totalMs: total })
}

// The pomodoro phase after this one. Breaks begin by themselves; work waits
// to be started, so a desk left alone doesn't run rounds on its own.
function nextPhase(clock, now, settings) {
  if (clock.phase === "work") {
    var long = clock.round >= settings.rounds
    return pomodoroPhase(now, long ? "longBreak" : "break", clock.round, settings, true)
  }
  return pomodoroPhase(now, "work", clock.phase === "longBreak" ? 1 : clock.round + 1, settings, false)
}

// The user moves on early. Skipping a break means wanting to work now.
function skip(clock, now, settings) {
  if (clock.mode !== "pomodoro" || clock.status === "idle") return clock
  var next = nextPhase(clock, now, settings)
  return next.waiting ? resume(next, now) : next
}

// { clock, event }: event is "" while there is time left, else "timer",
// "work" or "break", for what has just finished.
function advance(clock, now, settings) {
  if (clock.status !== "running" || clock.mode === "stopwatch" || clock.endsAt > now)
    return { clock: clock, event: "" }
  if (clock.mode === "pomodoro")
    return { clock: nextPhase(clock, now, settings), event: clock.phase === "work" ? "work" : "break" }
  return { clock: idle("timer"), event: "timer" }
}

// Milliseconds until the shown second changes.
function untilNextSecond(clock, now) {
  if (clock.mode === "stopwatch") return 1000 - elapsed(clock, now) % 1000
  var rest = remaining(clock, now) % 1000
  return rest === 0 ? 1000 : rest
}

function pad(number) { return number < 10 ? "0" + number : String(number) }

function format(ms, roundUp) {
  var seconds = roundUp ? Math.ceil(ms / 1000) : Math.floor(ms / 1000)
  var hours = Math.floor(seconds / 3600)
  var minutes = Math.floor(seconds / 60) % 60
  return (hours > 0 ? hours + ":" + pad(minutes) : String(minutes)) + ":" + pad(seconds % 60)
}

// A countdown shows a second until it is over, a stopwatch once it is.
function readout(clock, now) {
  return clock.mode === "stopwatch" ? format(elapsed(clock, now), false) : format(remaining(clock, now), true)
}

function finite(value, max) {
  var number = Number(value)
  return isFinite(number) && number >= 0 && number <= max ? number : null
}

// The saved clock, checked field by field: { clock, late }. late is true for
// a countdown that ran out so long ago that it should go unannounced.
function restore(text, now) {
  var none = { clock: idle(), late: false }
  var raw = null
  try { raw = JSON.parse(String(text || "")) } catch (e) { return none }
  if (raw === null || typeof raw !== "object") return none
  if (["timer", "pomodoro", "stopwatch"].indexOf(raw.mode) === -1) return none
  if (["running", "paused"].indexOf(raw.status) === -1) return { clock: idle(raw.mode), late: false }

  var clock = idle(raw.mode)
  clock.status = raw.status
  clock.label = typeof raw.label === "string" ? raw.label.slice(0, 200) : ""
  if (raw.mode === "stopwatch") {
    var since = finite(raw.since, now + MINUTE)
    var spent = finite(raw.spentMs, 1e12)
    if (since === null || spent === null) return none
    clock.since = Math.min(since, now)
    clock.spentMs = spent
    return { clock: clock, late: false }
  }

  var total = finite(raw.totalMs, MAX_MS)
  var ends = finite(raw.endsAt, now + MAX_MS)
  var left = finite(raw.leftMs, MAX_MS)
  if (total === null || ends === null || left === null) return none
  clock.totalMs = total
  clock.endsAt = ends
  clock.leftMs = left
  if (raw.mode === "pomodoro") {
    if (["work", "break", "longBreak"].indexOf(raw.phase) === -1) return none
    clock.phase = raw.phase
    clock.round = Math.max(1, Math.round(finite(raw.round, 12) || 1))
    clock.waiting = raw.waiting === true
  }
  if (clock.status === "running" && now - clock.endsAt > LATE_MS) return { clock: idle(raw.mode), late: true }
  return { clock: clock, late: false }
}
