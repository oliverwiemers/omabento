.pragma library

// How long ago, as { key, count } for a plural string, or null for a date.
// Both in milliseconds.
function age(moment, now) {
  var seconds = Math.max(0, now - moment) / 1000
  if (seconds < 60) return { key: "time.ago.now", count: 0 }
  if (seconds < 3600) return { key: "time.ago.minutes", count: Math.floor(seconds / 60) }
  if (seconds < 86400) return { key: "time.ago.hours", count: Math.floor(seconds / 3600) }
  if (seconds < 7 * 86400) return { key: "time.ago.days", count: Math.floor(seconds / 86400) }
  return null
}
