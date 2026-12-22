.pragma library

// Every word of the query has to turn up somewhere in the haystack.
function matches(query, haystack) {
  var words = String(query || "").toLowerCase().split(/\s+/).filter(function(word) { return word !== "" })
  var text = String(haystack || "").toLowerCase()
  for (var i = 0; i < words.length; i++)
    if (text.indexOf(words[i]) === -1) return false
  return true
}
