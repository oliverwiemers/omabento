const test = require("node:test")
const assert = require("node:assert/strict")
const load = require("./load.js")

const Files = load("core/Files.js")
const Shelf = load("tools/shelf/Model.js")
const Downloads = load("tools/downloads/Model.js")

test("paths and addresses", () => {
  for (const path of ["/home/a b/ü#1?.txt", "/x%20y", "/it's", "/"]) assert.equal(Files.fromUrl(Files.toUrl(path)), path)
  assert.equal(Files.toUrl("/a b/c"), "file:///a%20b/c")
  assert.equal(Files.fromUrl("file://localhost/tmp/x"), "/tmp/x")
  for (const other of ["https://a/b", "file://server/share", "/tmp/x", "", "file:///%zz"]) assert.equal(Files.fromUrl(other), "")
  assert.deepEqual([Files.name("/a/b/"), Files.name("/"), Files.folder("/a/b/c"), Files.folder("/a")], ["b", "/", "/a/b", "/"])
})

test("kinds of files", () => {
  assert.equal(Files.glyph("/x/Photo.JPG", false), Files.glyph("a.png", false))
  assert.notEqual(Files.glyph("a.png", false), Files.glyph("a.png", true))
  assert.equal(Files.glyph(".png", false), Files.glyph("unknown", false))
  const line = JSON.stringify({ of: 2, picture: "data:image/png;base64,AA==" })
  assert.deepEqual(Files.parsePicture(line), { of: 2, picture: "data:image/png;base64,AA==" })
  for (const picture of ["", "file:///tmp/a.png", "/a.png", "data:image/svg+xml;base64,AA==", "data:image/png;base64,", 7])
    assert.deepEqual(Files.parsePicture(JSON.stringify({ of: 0, picture })), { of: 0, picture: "" })
  for (const line of ["", "{", "null", "[]"]) assert.deepEqual(Files.parsePicture(line), { of: -1, picture: "" })
  assert.deepEqual([Files.hasPreview("a.png", 10), Files.hasPreview("a.png", 1e9), Files.hasPreview("a.pdf", 10)], [true, false, false])
})

test("sizes", () => {
  const text = bytes => { const s = Files.size(bytes); return s.value.toFixed(s.decimals) + s.unit }
  assert.deepEqual([0, 999, 999600, 1234567, 123456789, 2.5e9, -1].map(text), ["0B", "999B", "1.0MB", "1.2MB", "123MB", "2.5GB", "0B"])
})

test("what a drop brings", () => {
  assert.deepEqual(Shelf.things(["file:///a%20b", "file:///dir/"], "x"), [{ kind: "file", value: "/a b" }, { kind: "file", value: "/dir" }])
  assert.deepEqual(Shelf.things(["https://a.example/x"], "Title"), [{ kind: "link", value: "https://a.example/x" }])
  assert.deepEqual(Shelf.things([], " https://a.example/x \n"), [{ kind: "link", value: "https://a.example/x" }])
  assert.deepEqual(Shelf.things([], "two words"), [{ kind: "text", value: "two words" }])
  assert.deepEqual(Shelf.things(["javascript:alert(1)", "data:text/html,x"], ""), [])
  assert.deepEqual(Shelf.things([], "  "), [])
  assert.deepEqual(Shelf.lines("# note\r\nfile:///a\r\n\r\nfile:///b"), ["file:///a", "file:///b"])
})

test("the shelf keeps one of each, the newest first", () => {
  let items = Shelf.put([], [{ kind: "file", value: "/a" }, { kind: "file", value: "/b" }, { kind: "file", value: "/a" }])
  items = Shelf.put(items, [{ kind: "text", value: "hi" }, { kind: "file", value: "/b" }])
  assert.deepEqual(items.map(item => item.value), ["hi", "/b", "/a"])
  assert.deepEqual(Shelf.parse(Shelf.serialize(items)), items)
  assert.deepEqual(Shelf.without(items, ["file:/b"]).map(item => item.value), ["hi", "/a"])
  assert.equal(Shelf.put([], Array.from({ length: 99 }, (_, i) => ({ kind: "file", value: "/" + i }))).length, Shelf.LIMIT)
  assert.deepEqual(Shelf.parse('{"items": [null, 3, {"kind": "file", "value": "relative"}, {"kind": "link", "value": "file:///a"}, {"kind": "x", "value": "y"}]}'), [])
  for (const broken of ["", "[", "[]", "null"]) assert.deepEqual(Shelf.parse(broken), [])
})

test("the shelf hands things on", () => {
  const items = Shelf.put([], [{ kind: "file", value: "/a b" }, { kind: "link", value: "https://x.example/" }, { kind: "text", value: "t" }])
  assert.deepEqual(Shelf.mimeData(items), { "text/plain": "/a b\nhttps://x.example/\nt", "text/uri-list": "file:///a%20b\r\nhttps://x.example/\r\n" })
  assert.deepEqual(Shelf.mimeData([items[2]]), { "text/plain": "t" })
  assert.deepEqual(items.map(Shelf.title), ["a b", "x.example", "t"])
  assert.equal(Shelf.parseFiles("nonsense"), null)
  assert.deepEqual(Shelf.parseFiles('{"files": [{"path": "/a", "exists": true, "size": 3}]}'), { "/a": { exists: true, directory: false, size: 3, modified: 0 } })
})

const file = (name, size, modified = 1, directory = false) => ({ name, size, modified, directory })

test("a download that finishes", () => {
  const old = file("old.zip", 5)
  // Chromium
  assert.deepEqual(Downloads.finished([old, file("Unconfirmed 12.crdownload", 9)], [old, file("a.iso", 9, 7)]), ["a.iso"])
  assert.deepEqual(Downloads.finished([old, file("a.iso.crdownload", 9)], [old, file("a.iso", 9, 7)]), ["a.iso"])
  assert.deepEqual(Downloads.finished([file("Unconfirmed 12.crdownload", 9)], [file("a.iso.crdownload", 9)]), [])
  // Firefox
  assert.deepEqual(Downloads.finished([file("a.iso", 0), file("a.iso.part", 9)], [file("a.iso", 9, 7)]), ["a.iso"])
  // Called off
  assert.deepEqual(Downloads.finished([old, file("a.iso.crdownload", 9)], [old]), [])
  // Two at once, and something else saved meanwhile
  assert.deepEqual(Downloads.finished([file("a.part", 1), file("b.part", 1)], [file("a", 1, 3), file("b", 1, 4), file("c", 1, 5)]).sort(), ["a", "b"])
})

test("the list of downloads", () => {
  const entries = [file("a.iso", 0, 9), file("a.iso.part", 3, 9), file("new.pdf", 1, 8), file("dir", 0, 2, true), file("empty", 0, 1)]
  const rows = Downloads.rows(entries, "/d", { "a.iso.part": 8 })
  assert.deepEqual(rows.map(row => [row.title, row.running, row.size]), [["a.iso", true, 8], ["new.pdf", false, 1], ["dir", false, 0], ["empty", false, 0]])
  assert.equal(rows[1].path, "/d/new.pdf")
  assert.equal(Downloads.rows([file("Unconfirmed 1.crdownload", 1)], "/d")[0].title, "Unconfirmed 1.crdownload")
  assert.deepEqual({ ...Downloads.parseSizes("12 /d/a b.part\n\nstat: no\n") }, { "a b.part": 12 })
})
