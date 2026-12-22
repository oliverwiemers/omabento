const test = require("node:test")
const assert = require("node:assert/strict")
const load = require("./load.js")

const Links = load("tools/links/Model.js")

test("tracking goes, the rest stays as it was", () => {
  const cases = {
    "https://example.com/a?utm_source=x&id=7&utm_medium=y#part": "https://example.com/a?id=7#part",
    "https://example.com/?fbclid=abc": "https://example.com/",
    "https://example.com/?q=a%20b+c&gclid=1&x=%C3%A4": "https://example.com/?q=a%20b+c&x=%C3%A4",
    "HTTPS://Example.com/?UTM_Source=1": "HTTPS://Example.com/",
    "https://youtu.be/dQw4w9WgXcQ?si=abc&t=42": "https://youtu.be/dQw4w9WgXcQ?t=42",
    "https://www.youtube.com/watch?v=abc&feature=share&t=1m": "https://www.youtube.com/watch?v=abc&t=1m",
    "https://open.spotify.com/track/1?si=x": "https://open.spotify.com/track/1",
    "https://x.com/a/status/1?s=20&t=abc": "https://x.com/a/status/1",
    "https://www.amazon.de/Buch/dp/B0001/ref=sr_1_1?crid=1&keywords=buch&qid=2&sr=8-1&th=1": "https://www.amazon.de/Buch/dp/B0001?th=1",
    "https://www.amazon.co.uk/dp/B0001?pd_rd_w=1&pf_rd_p=2": "https://www.amazon.co.uk/dp/B0001",
    "https://www.google.com/search?q=omarchy&ei=1&ved=2&sca_esv=3&udm=14": "https://www.google.com/search?q=omarchy&udm=14",
    "https://user:pw@example.com:8443/x?utm_id=1&k=v": "https://user:pw@example.com:8443/x?k=v"
  }
  for (const [dirty, clean] of Object.entries(cases)) {
    const result = Links.clean(dirty)
    assert.equal(result.url, clean)
    assert.equal(result.changed, true)
  }
})

test("ordinary parameters are only dropped on the sites that track with them", () => {
  for (const url of [
    "https://example.com/?s=20&t=abc&ref=x&si=1&feature=y", "https://example.com/list?a=1&&b=2&",
    "https://example.com/?", "https://example.com", "https://notyoutube.com/watch?si=1",
    "https://google.evil.com/search?q=1&ved=2", "https://example.com/dp/ref=1", "https://example.com/#utm_source=1"
  ]) {
    const result = Links.clean(url)
    assert.equal(result.url, url)
    assert.equal(result.changed, false)
    assert.equal(result.valid, true)
  }
})

test("cleaning twice changes nothing more", () => {
  const once = Links.clean("https://www.youtube.com/redirect?q=https%3A%2F%2Fexample.com%2F%3Futm_source%3Dyt%26a%3D1").url
  assert.equal(once, "https://example.com/?a=1")
  assert.equal(Links.clean(once).changed, false)
})

test("redirects are unwrapped to web links only", () => {
  const result = Links.clean("https://www.google.com/url?sa=t&url=https%3A%2F%2Fexample.com%2Fa%3Fb%3Dc&usg=x")
  assert.deepEqual([result.url, result.unwrapped], ["https://example.com/a?b=c", true])
  assert.equal(Links.clean("https://l.facebook.com/l.php?u=https%3A%2F%2Fexample.com%2F%3Ffbclid%3D1&h=x").url, "https://example.com/")
  assert.equal(Links.clean("https://www.google.com/url?q=javascript:alert(1)").unwrapped, false)
  assert.equal(Links.clean("https://www.google.com/url?q=%2Fsearch").unwrapped, false)
})

test("text that isn't one link is left alone", () => {
  for (const text of ["", "hello", "see https://example.com/?utm_source=1", "ftp://example.com/?utm_source=1",
    "https://a.com/?utm_source=1\nhttps://b.com", "file:///etc/passwd", "https://", "https://a.com/?utm_x=" + "a".repeat(9000)]) {
    const result = Links.clean(text)
    assert.equal(result.valid, false, text.slice(0, 40))
    assert.equal(result.changed, false)
  }
  assert.equal(Links.clean("https://example.com/%E0%A4%A?utm_source=1&%E0%A4%A=2").url, "https://example.com/%E0%A4%A?%E0%A4%A=2")
})

test("removed parameters are named once", () => {
  assert.deepEqual(Links.clean("https://a.com/?utm_source=1&utm_source=2&gclid=3").removed, ["utm_source", "gclid"])
})
