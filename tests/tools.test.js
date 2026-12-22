const test = require("node:test")
const assert = require("node:assert/strict")
const load = require("./load.js")

const Snippets = load("tools/snippets/Model.js")
const Notes = load("tools/notes/Model.js")
const Processes = load("tools/processes/Model.js")
const Ports = load("tools/ports/Model.js")
const Time = load("core/Time.js")

test("snippets survive a round trip", () => {
  let list = Snippets.put([], "", "Greeting", "Hello {date}")
  list = Snippets.put(list, "", "", "\n  Second line is the name\nmore")
  assert.equal(list[1].name, "Second line is the name")
  assert.deepEqual(Snippets.parse(Snippets.serialize(list)), { snippets: list, error: false })
  list = Snippets.put(list, list[0].id, "Hi", "Hi!")
  assert.deepEqual([list.length, list[0].name, list[0].text], [2, "Hi", "Hi!"])
  assert.equal(Snippets.remove(list, list[0].id).length, 1)
})

test("a hand-written snippets file", () => {
  const { snippets, error } = Snippets.parse('[{"name":"a","text":"1"},{"id":"x","text":"2"},{"id":"x","text":"3"},{"text":""},7,null]')
  assert.equal(error, false)
  assert.deepEqual(snippets.map(entry => entry.text), ["1", "2", "3"])
  assert.equal(new Set(snippets.map(entry => entry.id)).size, 3)
  for (const text of ["{", "3", "{}", '{"snippets":{}}']) assert.equal(Snippets.parse(text).error, true, text)
  assert.deepEqual(Snippets.parse(" \n"), { snippets: [], error: false })
})

test("placeholders", () => {
  const dates = (kind, format) => `<${kind}|${format}>`
  assert.equal(Snippets.expand("{date} {time:HH:mm} {datetime}", "", dates), "<date|> <time|HH:mm> <datetime|>")
  assert.equal(Snippets.expand("[{clipboard}]", "$& {date}", dates), "[$& {date}]")
  assert.equal(Snippets.expand("if (a) { b } {unknown} {}", "", dates), "if (a) { b } {unknown} {}")
  assert.equal(Snippets.needsClipboard("a {clipboard}"), true)
  assert.equal(Snippets.needsClipboard("a {date}"), false)
})

test("finding a snippet by name", () => {
  const list = [{ id: "1", name: "Mail", text: "" }, { id: "2", name: "Mail signature", text: "" }, { id: "3", name: "Address", text: "" }]
  assert.equal(Snippets.find(list, "mail").id, "1")
  assert.equal(Snippets.find(list, "add").id, "3")
  assert.equal(Snippets.find(list, "mai"), null)
  assert.equal(Snippets.find(list, ""), null)
})

test("note names", () => {
  const date = new Date(2026, 0, 5, 9, 3, 7)
  assert.equal(Notes.newName(date, []), "2026-01-05-090307.md")
  assert.equal(Notes.newName(date, ["2026-01-05-090307.md", "2026-01-05-090307-2.md"]), "2026-01-05-090307-3.md")
  assert.equal(Notes.validName("a.md"), true)
  for (const name of ["../a.md", "a/b.md", ".hidden.md", "a.txt", ""]) assert.equal(Notes.validName(name), false, name)
  assert.deepEqual(Notes.parseList('{"notes":[{"file":"../x.md","title":"t","modified":1},{"file":"a.md","title":"t","modified":1}]}').map(n => n.file), ["a.md"])
  assert.deepEqual(Notes.parseList("nope"), [])
  assert.deepEqual(Time.age(1000, 1000 + 7200e3), { key: "time.ago.hours", count: 2 })
  assert.equal(Time.age(0, 1e12), null)
})

test("processes sort, and know their children", () => {
  const rows = Processes.parse(JSON.stringify({ processes: [
    { pid: 10, start: 1, parent: 1, name: "a", cpu: 1, memory: 300 },
    { pid: 11, start: 1, parent: 10, name: "b", cpu: 9, memory: 100 },
    { pid: 12, start: 1, parent: 11, name: "c", cpu: 1, memory: 900 },
    { pid: "x", start: 1, name: "bad" }
  ] }))
  assert.equal(rows.length, 3)
  assert.deepEqual(Processes.sorted(rows, "cpu").map(row => row.pid), [11, 12, 10])
  assert.deepEqual(Processes.sorted(rows, "memory").map(row => row.pid), [12, 10, 11])
  assert.deepEqual(Processes.descendants(rows, 10), [11, 12])
  assert.deepEqual(Processes.descendants(rows, 12), [])
  assert.equal(Processes.parse("{"), null)
  assert.deepEqual(Processes.memorySize(1536 * 1024 * 1024), { value: 1.5, unit: "GB", decimals: 1 })
})

test("addresses are named by the one that matters", () => {
  assert.equal(Ports.addressText(["127.0.0.53%lo", "172.17.0.1", "127.0.0.54"]), "172.17.0.1 +2")
  assert.equal(Ports.addressText(["[fd7a::1]%tailscale0"]), "fd7a::1")
  assert.equal(Ports.addressText([]), "")
  assert.equal(Ports.url({ protocol: "tcp", port: 53, addresses: ["172.17.0.1", "127.0.0.54"] }), "http://localhost:53")
})

test("who can reach a port, and where a browser finds it", () => {
  assert.equal(Ports.scope(["127.0.0.1", "[::1]"]), "local")
  assert.equal(Ports.scope(["127.0.0.53%lo"]), "local")
  assert.equal(Ports.scope(["127.0.0.1", "0.0.0.0"]), "all")
  assert.equal(Ports.scope(["*"]), "all")
  assert.equal(Ports.scope(["100.64.0.1%tailscale0"]), "some")
  const row = (addresses, protocol = "tcp") => ({ protocol, port: 80, addresses })
  assert.equal(Ports.url(row(["[::]"])), "http://localhost:80")
  assert.equal(Ports.url(row(["100.64.0.1%tailscale0"])), "http://100.64.0.1:80")
  assert.equal(Ports.url(row(["[fd7a::1]%ts0"])), "http://[fd7a::1]:80")
  assert.equal(Ports.url(row(["*"], "udp")), "")
})

test("abbreviations", () => {
  let list = Snippets.put([], "", "Mail", "me@example.org", " :me ")
  list = Snippets.put(list, "", "Short", "x", "a")
  list = Snippets.put(list, "", "Spaced", "x", "a b")
  assert.deepEqual(list.map(entry => entry.abbreviation), [":me", undefined, undefined])
  assert.deepEqual(Snippets.parse(Snippets.serialize(list)).snippets, list)
  assert.equal(Snippets.abbreviated(list, ":me", "").name, "Mail")
  assert.equal(Snippets.abbreviated(list, ":me", list[0].id), null)
  assert.equal(Snippets.abbreviated(list, "", ""), null)
  assert.equal("abbreviation" in Snippets.put(list, list[0].id, "Mail", "me", "")[0], false)
})

test("date formats for espanso", () => {
  for (const [qt, strftime] of [
    ["dd.MM.yy", "%d.%m.%y"], ["M/d/yy h:mm AP", "%-m/%-d/%y %-I:%M %p"], ["yyyy-MM-ddTHH:mm:ss.zzz", "%Y-%m-%dT%H:%M:%S.%3f"],
    ["dddd, d. MMMM", "%A, %-d. %B"], ["hh 'Uhr' ''", "%H Uhr '"], ["'o''clock' 100%", "o'clock 100%%"], ["h a", "%-I %P"]
  ]) assert.equal(Snippets.strftime(qt), strftime, qt)
})

test("the file for espanso", () => {
  const formatOf = kind => ({ date: "dd.MM.yy", time: "HH:mm", datetime: "dd.MM.yy HH:mm" })[kind]
  const of = list => Snippets.espansoFile(list, formatOf, "de-DE")
  assert.equal(of([{ name: "a", text: "b" }]), `${Snippets.ESPANSO_HEAD}\nmatches: []\n`)
  const text = of([
    { name: 'Say "hi"', text: "Hi {clipboard}, {date} {date} {time:HH}\n{{ x }} {date:} ${y}", abbreviation: ":hi" },
    { name: "again", text: "z", abbreviation: ":hi" }, { name: "Plain", text: "# - a: b\u0085\ud83d\ude00\ud83d", abbreviation: ":p" }
  ])
  assert.equal(text, String.raw`# Written by Omabento from its snippets. Changes made here are lost.
matches:
  - trigger: ":hi"
    label: "Say \"hi\""
    replace: "Hi {{part1}}, {{part2}} {{part2}} {{part3}}\n\\{\\{ x \\}\\} {date:} ${"$"}{y}"
    vars:
      - name: part1
        type: clipboard
      - name: part2
        type: date
        params:
          format: "%d.%m.%y"
          locale: "de-DE"
      - name: part3
        type: date
        params:
          format: "%H"
          locale: "de-DE"
  - trigger: ":p"
    label: "Plain"
    replace: "# - a: b\u0085😀${"\ufffd"}"
`)
  assert.equal(Snippets.isOurs(text), true)
  assert.equal(Snippets.isOurs("matches:\n"), false)
})
