.pragma library

// Keyboard movement over grids stacked on top of each other, such as the
// tools above the Omarchy shortcuts. sections is [{ count, columns }], and an
// index counts on through all of them.

function total(sections) {
  return sections.reduce(function(sum, section) { return sum + section.count }, 0)
}

function locate(index, sections) {
  var start = 0
  for (var s = 0; s < sections.length; s++) {
    if (index < start + sections[s].count) {
      var offset = index - start
      return { section: s, start: start, row: Math.floor(offset / sections[s].columns), column: offset % sections[s].columns }
    }
    start += sections[s].count
  }
  return null
}

// The cell of `row` that sits under `fraction` of the width.
function cellAt(section, start, row, fraction) {
  var column = Math.min(section.columns - 1, Math.floor(fraction * section.columns))
  return start + Math.min(section.count - 1, row * section.columns + column)
}

function move(index, dx, dy, sections) {
  var count = total(sections)
  if (count === 0) return -1
  var at = locate(index, sections)
  if (!at) return 0
  if (dx !== 0) return Math.max(0, Math.min(count - 1, index + dx))
  if (dy === 0) return index

  var section = sections[at.section]
  var fraction = (at.column + 0.5) / section.columns
  var rows = Math.ceil(section.count / section.columns)
  var row = at.row + dy
  if (row >= 0 && row < rows) return cellAt(section, at.start, row, fraction)

  // Off the edge of this grid: on into the next one that holds anything.
  var start = at.start
  if (dy > 0) {
    for (var below = at.section + 1; below < sections.length; below++) {
      start += sections[below - 1].count
      if (sections[below].count > 0) return cellAt(sections[below], start, 0, fraction)
    }
    return index
  }
  for (var above = at.section - 1; above >= 0; above--) {
    start -= sections[above].count
    if (sections[above].count > 0)
      return cellAt(sections[above], start, Math.ceil(sections[above].count / sections[above].columns) - 1, fraction)
  }
  return index
}
