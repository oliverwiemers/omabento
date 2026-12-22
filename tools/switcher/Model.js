.pragma library

// The windows the switcher shows, given Windows.parse()'s list. A window on
// a special workspace that isn't Omarchy's dock is out of the way on purpose.
function shown(windows, onlyHere) {
  var kept = windows.filter(function(entry) { return !entry.special })
  if (!onlyHere) return kept
  // The one in use is the one used last.
  var here = kept.filter(function(entry) { return !entry.minimized })[0]
  return here ? kept.filter(function(entry) { return entry.workspace === here.workspace }) : kept
}

function step(index, count, delta) { return count === 0 ? 0 : ((index + delta) % count + count) % count }

// Cards of one height, their widths after the windows', in rows that fit:
// { height, rows: [[index...]], widths }. The height shrinks until they do.
function layout(windows, width, height, gap, tallest, foot) {
  for (var size = tallest; ; size = Math.floor(size * 0.86)) {
    var widths = windows.map(function(entry) {
      return Math.round(Math.max(size * 0.75, Math.min(size * 1.9, size * entry.width / entry.height)))
    })
    var rows = [[]], used = 0
    widths.forEach(function(wide, index) {
      var row = rows[rows.length - 1]
      if (row.length > 0 && used + gap + wide > width) {
        row = []
        rows.push(row)
        used = 0
      }
      used += (row.length > 0 ? gap : 0) + wide
      row.push(index)
    })
    if (size < 48 || rows.length * (size + foot) + (rows.length - 1) * gap <= height) return { height: size, rows: rows, widths: widths }
  }
}

// The card above (-1) or below (1), whichever is closest.
function vertical(plan, index, delta, gap) {
  var at = -1
  plan.rows.forEach(function(row, number) { if (row.indexOf(index) >= 0) at = number })
  var target = plan.rows[at + delta]
  if (at < 0 || !target) return index
  var middle = centers(plan, plan.rows[at], gap)[plan.rows[at].indexOf(index)]
  var best = target[0], distance = Infinity
  centers(plan, target, gap).forEach(function(center, position) {
    if (Math.abs(center - middle) < distance) {
      distance = Math.abs(center - middle)
      best = target[position]
    }
  })
  return best
}

// From the middle of the row.
function centers(plan, row, gap) {
  var total = row.reduce(function(sum, index) { return sum + plan.widths[index] }, 0) + gap * (row.length - 1)
  var x = -total / 2
  return row.map(function(index) {
    var center = x + plan.widths[index] / 2
    x += plan.widths[index] + gap
    return center
  })
}
