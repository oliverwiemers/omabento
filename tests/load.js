// Loads one of the QML JavaScript libraries into Node. They are plain
// scripts apart from the .pragma line, which only the QML engine reads.
const fs = require("node:fs")
const path = require("node:path")
const vm = require("node:vm")

module.exports = function load(file) {
  const source = fs.readFileSync(path.join(__dirname, "..", file), "utf8")
  if (!source.startsWith(".pragma library\n")) throw new Error(`${file} is not a .pragma library`)
  // Run in this realm, so its arrays and objects compare equal to the tests'.
  const names = [...source.matchAll(/^(?:function|var)\s+([A-Za-z_]\w*)/gm)].map(match => match[1])
  return vm.runInThisContext(`(function() {${source.replace(".pragma library", "")}\nreturn {${names.join(",")}}})`, { filename: file })()
}
