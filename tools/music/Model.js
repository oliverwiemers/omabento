.pragma library

// What a player says about itself is anyone's text: one line, and not endless.
function line(text) {
  return String(text || "").replace(/\s+/g, " ").trim().slice(0, 300)
}

// playerctld speaks for the player used last, which is on the list as well.
function known(players) {
  return (players || []).filter(function(player) {
    if (!player || (line(player.trackTitle) === "" && line(player.trackArtist) === "")) return false
    return String(player.dbusName).indexOf("playerctld") === -1
  })
}

// The one picked by hand, unless it rests while another plays.
function pick(players, chosen) {
  var mine = null
  var playing = null
  players.forEach(function(player) {
    if (player.dbusName === chosen) mine = player
    if (player.isPlaying && !playing) playing = player
  })
  return mine && (mine.isPlaying || !playing) ? mine : playing || players[0] || null
}

function after(players, player) {
  var index = players.indexOf(player)
  return players.length > 0 ? players[(index + 1) % players.length] : null
}

// Where a player says its cover is, if that is on this computer: asking for one
// from the web would tell its server.
var MAX_COVER = 7000000
function art(url) {
  var text = String(url || "")
  return text.length <= MAX_COVER && /^(\/|file:\/\/(localhost)?\/|data:image\/)/.test(text) ? text : ""
}

// Whether something is a song worth asking about: a call or a stream has no
// artist or no end.
function isSong(title, artist, seconds) {
  return title !== "" && artist !== "" && seconds >= 30 && seconds <= 1200
}

// 3:05, 1:02:03
function clock(seconds) {
  var whole = Math.max(0, Math.floor(Number(seconds) || 0))
  var two = function(number) { return (number < 10 ? "0" : "") + number }
  var hours = Math.floor(whole / 3600)
  var minutes = Math.floor(whole / 60) % 60
  return (hours > 0 ? hours + ":" + two(minutes) : minutes) + ":" + two(whole % 60)
}

// --- lyrics ------------------------------------------------------------------

var NOTHING = { state: "", synced: false, lines: [] }

// What libexec/lyrics.py says, as { state, synced, lines: [{ at, text }] }.
function parse(text) {
  var raw = null
  try { raw = JSON.parse(text) } catch (e) {}
  if (!raw || ["found", "instrumental", "none", "offline"].indexOf(raw.state) === -1 || !Array.isArray(raw.lines))
    return { state: "offline", synced: false, lines: [] }
  return {
    state: raw.state, synced: raw.synced === true,
    lines: raw.lines.filter(Array.isArray).map(function(entry) { return { at: Number(entry[0]) || 0, text: line(entry[1]) } })
  }
}

// The line being sung, or -1 before the first.
function lineAt(lines, ms) {
  var low = 0
  var high = lines.length
  while (low < high) {
    var middle = (low + high) >> 1
    if (lines[middle].at <= ms) low = middle + 1
    else high = middle
  }
  return low - 1
}

// Until the next one, or -1 after the last.
function untilNext(lines, ms) {
  var next = lineAt(lines, ms) + 1
  return next < lines.length ? lines[next].at - ms : -1
}

// --- level -------------------------------------------------------------------

// A peak as a height from 0 to 1. Quickshell gives its cube root already, as
// volumes are given, which is about how loud it sounds.
function level(peak) {
  return Math.max(0, Math.min(1, Number(peak) || 0))
}

function pushed(levels, value, size) {
  return levels.concat([value]).slice(-size)
}
