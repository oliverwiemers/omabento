const test = require("node:test")
const assert = require("node:assert/strict")
const load = require("./load.js")

const Music = load("tools/music/Model.js")
const TapHold = load("tools/taphold/Model.js")

const player = (dbusName, isPlaying, trackTitle = "T") => ({ dbusName, isPlaying, trackTitle })

test("the player that plays, unless another was picked", () => {
  const a = player("a", false), b = player("b", true), c = player("c", true)
  assert.deepEqual(Music.known([a, null, player("d", true, ""), player("org.mpris.MediaPlayer2.playerctld", true)]), [a])
  assert.equal(Music.pick([a, b, c], ""), b)
  assert.equal(Music.pick([a, b, c], "c"), c)
  assert.equal(Music.pick([a, b], "a"), b)
  assert.equal(Music.pick([a, player("e", false)], "e").dbusName, "e")
  assert.equal(Music.pick([], "a"), null)
  assert.equal(Music.after([a, b], b), a)
  assert.equal(Music.after([], null), null)
})

test("only pictures from this computer", () => {
  for (const url of ["file:///tmp/a.png", "file://localhost/tmp/a.png", "/tmp/a.png", "data:image/png;base64,AA=="])
    assert.equal(Music.art(url), url)
  for (const url of ["https://example.org/a.png", "file://server/a.png", "data:text/html,x", "image://icon/x", "", null, "/" + "a".repeat(8e6)])
    assert.equal(Music.art(url), "", String(url).slice(0, 40))
})

test("what is a song", () => {
  assert.equal(Music.isSong("T", "A", 200), true)
  for (const [title, artist, length] of [["T", "", 200], ["", "A", 200], ["T", "A", 0], ["T", "A", 29], ["T", "A", 3600]])
    assert.equal(Music.isSong(title, artist, length), false)
  assert.deepEqual([0, 65.9, 3723, NaN].map(Music.clock), ["0:00", "1:05", "1:02:03", "0:00"])
})

test("the line being sung", () => {
  const { state, lines, synced } = Music.parse('{"state":"found","synced":true,"lines":[[1000,"a\\nb"],[2000,""],[2000,"c"],7]}')
  assert.deepEqual([state, synced, lines.map(line => line.text)], ["found", true, ["a b", "", "c"]])
  assert.deepEqual([0, 1000, 1999, 2000, 9000].map(ms => Music.lineAt(lines, ms)), [-1, 0, 0, 2, 2])
  assert.deepEqual([0, 1500, 2000].map(ms => Music.untilNext(lines, ms)), [1000, 500, -1])
  assert.equal(Music.lineAt([], 5), -1)
  for (const text of ["", "[]", "null", '{"state":"x","lines":[]}', '{"state":"found"}']) assert.equal(Music.parse(text).state, "offline", text)
})

test("loudness as a height", () => {
  assert.deepEqual([0, -1, NaN, undefined, 0.4, 1, 2].map(Music.level), [0, 0, 0, 0, 0.4, 1, 1])
  assert.deepEqual(Music.pushed([1, 2, 3], 4, 3), [2, 3, 4])
})

test("keys tapped and held", () => {
  let rules = TapHold.set({}, "capslock", "tap", "esc")
  rules = TapHold.set(rules, "capslock", "hold", "control")
  rules = TapHold.set(rules, "tab", "hold", "hyper")
  assert.deepEqual(TapHold.words(rules), ["capslock:esc:control", "tab:same:hyper"])
  rules = TapHold.set(rules, "tab", "hold", "same")
  assert.deepEqual(rules, { capslock: { tap: "esc", hold: "control" } })
  assert.equal(TapHold.same(rules, { capslock: { hold: "control", tap: "esc" } }), true)
  assert.equal(TapHold.same(rules, {}), false)
  assert.deepEqual(TapHold.choices("space", "tap"), ["same"])
  assert.ok(!TapHold.choices("leftshift", "tap").includes("none"))
  assert.ok(!TapHold.choices("leftshift", "hold").includes("shift"))
  assert.ok(!TapHold.choices("esc", "tap").includes("esc"))
  const found = TapHold.parse('{"installed":true,"running":false,"others":["/etc/keyd/a.conf"],"rules":[["capslock","esc","control"],["x","esc","control"],["tab","rm","control"],3]}')
  assert.deepEqual(found, { installed: true, running: false, others: ["/etc/keyd/a.conf"], rules: { capslock: { tap: "esc", hold: "control" } } })
  assert.equal(TapHold.parse("{"), null)
})
