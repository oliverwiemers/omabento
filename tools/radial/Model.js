.pragma library

// The ring: places clockwise from the top, picked by direction alone, so a
// quick flick is enough and nobody has to hit anything.

var MOST = 8

function place(index, count, radius) {
  var angle = 2 * Math.PI * index / count - Math.PI / 2
  return { x: radius * Math.cos(angle), y: radius * Math.sin(angle) }
}

// The place the pointer is towards, or -1 while it is within `dead` of the middle.
function pick(dx, dy, count, dead) {
  if (count === 0 || Math.sqrt(dx * dx + dy * dy) < dead) return -1
  var turn = (Math.atan2(dy, dx) + Math.PI / 2) / (2 * Math.PI)
  return ((Math.round(turn * count) % count) + count) % count
}

// { x, y } from what Hyprland says of the pointer, or null.
function parse(text) {
  var raw = null
  try { raw = JSON.parse(String(text || "")) } catch (e) {}
  return raw && isFinite(raw.x) && isFinite(raw.y) ? { x: Number(raw.x), y: Number(raw.y) } : null
}

// The middle, where the whole ring still fits.
function middle(at, extent, reach) {
  return extent < reach * 2 ? extent / 2 : Math.max(reach, Math.min(extent - reach, at))
}

function moved(items, index, delta) {
  var to = index + delta
  if (index < 0 || index >= items.length || to < 0 || to >= items.length) return null
  var next = items.slice()
  next.splice(to, 0, next.splice(index, 1)[0])
  return next
}

function without(items, index) { return items.filter(function(_, at) { return at !== index }) }

function withItem(items, id) { return items.length >= MOST || items.indexOf(id) >= 0 ? items : items.concat([id]) }
