const test = require("node:test")
const assert = require("node:assert/strict")
const load = require("./load.js")

const Timer = load("tools/timer/Model.js")
const MIN = 60000
const T0 = 1700000000000
const settings = { workMinutes: 25, breakMinutes: 5, longBreakMinutes: 15, rounds: 2, sound: true }

test("durations", () => {
  const cases = {
    "12": 12 * MIN, "0.5": 30000, "1,5": 90000, "90s": 90000, "5m": 5 * MIN, "5 min": 5 * MIN, "1h30m": 90 * MIN,
    "1h 5": 65 * MIN, "2 hours": 120 * MIN, "1h 10s": 60 * MIN + 10000, "4:30": 270000, "1:00:05": 3605000,
    "": 0, "abc": 0, "0": 0, "-5": 0, "25h": 0, "5:99": 0, "m": 0, "5 5": 0
  }
  for (const [text, ms] of Object.entries(cases)) assert.equal(Timer.parseDuration(text), ms, JSON.stringify(text))
})

test("a duration and a name", () => {
  assert.deepEqual(Timer.parseEntry("10 Tea"), { ms: 10 * MIN, label: "Tea" })
  assert.deepEqual(Timer.parseEntry(" 1h 30m  Bake  bread 2"), { ms: 90 * MIN, label: "Bake bread 2" })
  assert.deepEqual(Timer.parseEntry("4:30"), { ms: 270000, label: "" })
  assert.deepEqual(Timer.parseEntry("Tea 10"), { ms: 0, label: "" })
  assert.deepEqual(Timer.parseEntry(""), { ms: 0, label: "" })
})

test("a countdown runs, pauses and ends", () => {
  let clock = Timer.startTimer(T0, 10 * MIN, "Tea")
  assert.equal(Timer.readout(clock, T0), "10:00")
  assert.equal(Timer.readout(clock, T0 + 500), "10:00")
  assert.equal(Timer.readout(clock, T0 + 1000), "9:59")
  assert.equal(Timer.progress(clock, T0 + 5 * MIN), 0.5)
  clock = Timer.pause(clock, T0 + 4 * MIN)
  assert.equal(Timer.remaining(clock, T0 + 60 * MIN), 6 * MIN)
  clock = Timer.resume(clock, T0 + 60 * MIN)
  assert.equal(Timer.advance(clock, T0 + 65 * MIN, settings).event, "")
  const done = Timer.advance(clock, T0 + 66 * MIN, settings)
  assert.equal(done.event, "timer")
  assert.equal(done.clock.status, "idle")
})

test("time can be added and taken", () => {
  const clock = Timer.startTimer(T0, 5 * MIN)
  assert.equal(Timer.remaining(Timer.adjust(clock, T0, MIN), T0), 6 * MIN)
  assert.equal(Timer.remaining(Timer.adjust(clock, T0, -10 * MIN), T0), 1000)
  assert.equal(Timer.remaining(Timer.adjust(Timer.pause(clock, T0), T0, MIN), T0), 6 * MIN)
})

test("a stopwatch counts across pauses", () => {
  let clock = Timer.startStopwatch(T0)
  clock = Timer.pause(clock, T0 + 5000)
  clock = Timer.resume(clock, T0 + 60000)
  assert.equal(Timer.elapsed(clock, T0 + 62000), 7000)
  assert.equal(Timer.readout(clock, T0 + 62900), "0:07")
  assert.equal(Timer.advance(clock, T0 + 1e9, settings).event, "")
})

test("pomodoro: breaks start by themselves, work waits", () => {
  let clock = Timer.startPomodoro(T0, settings)
  let step = Timer.advance(clock, T0 + 25 * MIN, settings)
  assert.equal(step.event, "work")
  assert.deepEqual([step.clock.phase, step.clock.status, step.clock.round], ["break", "running", 1])
  step = Timer.advance(step.clock, T0 + 30 * MIN, settings)
  assert.equal(step.event, "break")
  assert.deepEqual([step.clock.phase, step.clock.status, step.clock.round, step.clock.waiting], ["work", "paused", 2, true])
  assert.equal(Timer.advance(step.clock, T0 + 1e9, settings).event, "")
  clock = Timer.resume(step.clock, T0 + 40 * MIN)
  assert.equal(clock.waiting, false)
  step = Timer.advance(clock, T0 + 65 * MIN, settings)
  assert.equal(step.clock.phase, "longBreak")
  assert.equal(Timer.remaining(step.clock, T0 + 65 * MIN), 15 * MIN)
  step = Timer.advance(step.clock, T0 + 80 * MIN, settings)
  assert.deepEqual([step.clock.phase, step.clock.round], ["work", 1])
})

test("a break that ran out during a suspend still leaves a whole phase", () => {
  const clock = Timer.startPomodoro(T0, settings)
  const step = Timer.advance(clock, T0 + 600 * MIN, settings)
  assert.equal(Timer.remaining(step.clock, T0 + 600 * MIN), 5 * MIN)
})

test("skipping a break starts the work", () => {
  const rest = Timer.skip(Timer.startPomodoro(T0, settings), T0 + MIN, settings)
  assert.equal(rest.phase, "break")
  const work = Timer.skip(rest, T0 + 2 * MIN, settings)
  assert.deepEqual([work.phase, work.status, work.round, work.waiting], ["work", "running", 2, false])
})

test("a saved clock comes back as it was", () => {
  for (const clock of [
    Timer.startTimer(T0, 10 * MIN, "Tea"), Timer.pause(Timer.startTimer(T0, 10 * MIN), T0 + MIN),
    Timer.startStopwatch(T0), Timer.pause(Timer.startStopwatch(T0), T0 + 5000),
    Timer.startPomodoro(T0, settings), Timer.idle()
  ]) assert.deepEqual(Timer.restore(JSON.stringify(clock), T0 + 2 * MIN), { clock, late: false })
})

test("a countdown that ended while the shell was down", () => {
  const saved = JSON.stringify(Timer.startTimer(T0, MIN, "Tea"))
  const soon = Timer.restore(saved, T0 + 10 * MIN)
  assert.equal(soon.late, false)
  assert.equal(Timer.advance(soon.clock, T0 + 10 * MIN, settings).event, "timer")
  const late = Timer.restore(saved, T0 + 600 * MIN)
  assert.equal(late.late, true)
  assert.equal(late.clock.status, "idle")
})

test("nonsense in the state file is an idle clock", () => {
  for (const text of ["", "{", "null", "[]", "7", '{"mode":"x","status":"running"}',
    '{"mode":"timer","status":"running","endsAt":"soon","totalMs":1,"leftMs":0}',
    '{"mode":"timer","status":"running","endsAt":1e99,"totalMs":1,"leftMs":0}',
    '{"mode":"pomodoro","status":"running","endsAt":1700000000000,"totalMs":1,"leftMs":0,"phase":"nap"}'
  ]) assert.equal(Timer.restore(text, T0).clock.status, "idle", text)
})

test("the next tick falls on a second", () => {
  const clock = Timer.startTimer(T0, 10000)
  assert.equal(Timer.untilNextSecond(clock, T0 + 300), 700)
  assert.equal(Timer.untilNextSecond(clock, T0), 1000)
  assert.equal(Timer.untilNextSecond(Timer.startStopwatch(T0), T0 + 1300), 700)
})
