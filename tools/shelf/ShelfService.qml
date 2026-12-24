import QtQuick
import Quickshell.Io
import "../../core"
import "../../core/Config.js" as Config
import "../../core/Files.js" as Files
import "Model.js" as Model

// A place to put files, links and text down on the way from one window to
// another. Files stay where they are; the shelf remembers where that is.
//
// What is on it, and the little window it can also be: that one stays on
// show, on every workspace, until it is closed or empty.
Item {
  id: root

  required property var service

  readonly property bool keep: Config.shelfKeep(service.config)
  readonly property var items: Model.parse(stored.text)
  // What is known about the files, by path.
  property var about: ({})

  function setKeep(on) { service.setValue("shelf", "keep", on) }

  function save(next) { stored.write(Model.serialize(next)) }

  function put(things) {
    if (things.length === 0) return false
    save(Model.put(items, things))
    return true
  }
  function remove(ids) { save(Model.without(items, ids)) }
  function clear() { save([]) }

  function missing(item) {
    return item.kind === "file" && !!about[item.value] && !about[item.value].exists
  }
  // Without the files that are gone: nobody could take those.
  readonly property var present: items.filter(function(item) { return !root.missing(item) })

  // After a drag out. Files, Omarchy's file manager, moves what it is given,
  // so what was taken is off the shelf unless it is to stay.
  function carried(things, taken) {
    if (taken && !keep) {
      remove(things.map(function(item) { return item.id }))
      if (items.length === 0) pinned = false
    }
    refresh()
    // A big one may still be on its way.
    later.restart()
  }

  // Everything that can say what it holds, from a drop. True if it was used.
  function drop(event) {
    var urls = event.hasUrls ? event.urls.map(String) : []
    return put(Model.things(urls, event.hasText ? event.text : ""))
  }

  function open(item) {
    service.run(["xdg-open", item.kind === "file" ? item.value : Model.address(item)])
  }
  function reveal(item) { service.reveal(item.value) }

  // Files are copied as files, so they can be pasted into a folder.
  function copy(things) {
    var data = Model.mimeData(things)
    var list = data["text/uri-list"]
    var files = things.every(function(item) { return item.kind === "file" })
    writer.send(files ? "write-files" : "write", files ? list : data["text/plain"])
  }

  function paste() { if (!reader.running) reader.running = true }

  // --- the window ----------------------------------------------------------

  property bool shown: false
  // Opened on purpose, so it stays when there is nothing on it.
  property bool pinned: false
  property string screenName: ""
  // Told by the window: it is still to be seen, and something is being dragged off it.
  property bool fading: false
  property bool dragging: false

  // `screen` is where it should be, "" for the monitor in use.
  function show(screen, onPurpose) {
    if (!shown) screenName = screen
    if (onPurpose) pinned = true
    shown = true
    refresh()
  }
  function hide() {
    shown = false
    pinned = false
  }
  function toggle() {
    if (shown) hide()
    else show("", true)
  }

  Loader {
    readonly property bool wanted: root.shown || root.fading
    onWantedChanged: if (wanted) setSource("ShelfWindow.qml", { service: root.service, shelf: root }); else source = ""
  }

  // --- behind it -----------------------------------------------------------

  function refresh() {
    if (looker.running) looker.again = true
    else {
      looker.again = false
      var paths = items.filter(function(item) { return item.kind === "file" }).map(function(item) { return item.value })
      if (paths.length === 0) return
      looker.command = service.system(["files"].concat(paths))
      looker.running = true
    }
  }
  onItemsChanged: refresh()

  StoredFile {
    id: stored
    service: root.service
    folder: "state"
    slot: "shelf"
    path: root.service.ready ? root.service.stateDir + "/shelf.json" : ""
  }

  Timer { id: later; interval: 3000; onTriggered: root.refresh() }

  Process {
    id: looker
    property bool again: false
    stdout: StdioCollector {
      onStreamFinished: {
        var found = Model.parseFiles(text)
        if (found) root.about = found
      }
    }
    onExited: if (again) Qt.callLater(root.refresh)
  }

  Process {
    id: writer
    property string request: ""
    function send(verb, text) {
      if (running) return
      request = text
      command = root.service.clipboardCommand([verb])
      stdinEnabled = true
      running = true
    }
    onStarted: {
      write(request)
      request = ""
      stdinEnabled = false
    }
  }

  Process {
    id: reader
    command: root.service.clipboardCommand(["read"])
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var found = JSON.parse(text)
          root.put(Model.things(Model.lines(found.files), found.text))
        } catch (e) {}
      }
    }
  }

  // --- previews ------------------------------------------------------------

  // { path: { stamp, picture } }, made by libexec/picture.py and never here: what
  // is called photo.png can be anything.
  property var previews: ({})
  readonly property var unseen: !shown ? [] : items.filter(function(item) {
    var known = root.about[item.value]
    var made = root.previews[item.value]
    return item.kind === "file" && !!known && Files.hasPreview(item.value, known.size) && (!made || made.stamp !== root.stamp(known))
  }).map(function(item) { return item.value })
  function stamp(known) { return known.modified + ":" + known.size }
  function preview(path) {
    var made = previews[path]
    return made ? made.picture : ""
  }

  onUnseenChanged: draw()
  function draw() {
    if (unseen.length === 0 || painter.running) return
    painter.paths = unseen
    painter.stamps = unseen.map(function(path) { return root.stamp(root.about[path]) })
    painter.stdinEnabled = true
    painter.running = true
  }

  Process {
    id: painter
    property var paths: []
    property var stamps: []
    property var made: ({})
    command: root.service.program("picture.py", ["96"])
    onStarted: {
      made = ({})
      write(JSON.stringify(paths))
      stdinEnabled = false
    }
    stdout: SplitParser {
      onRead: function(line) {
        var found = Files.parsePicture(line)
        if (found.of < painter.paths.length && found.of >= 0) painter.made[painter.paths[found.of]] = found.picture
      }
    }
    // All at once, so that nothing is drawn sixty times. One that wasn't answered
    // isn't asked for again either.
    onExited: {
      var next = ({})
      root.items.forEach(function(item) { if (root.previews[item.value]) next[item.value] = root.previews[item.value] })
      paths.forEach(function(path, index) { next[path] = { stamp: stamps[index], picture: made[path] || "" } })
      root.previews = next
      Qt.callLater(root.draw)
    }
  }

  // --- omabento shelf ------------------------------------------------------

  function command(name, argument) {
    if (name === "toggle") toggle()
    else if (name === "show") show("", true)
    else if (name === "hide") hide()
    else if (name === "clear") clear()
    else if (name === "list") return JSON.stringify(items.map(function(item) { return item.value }))
    else if (name === "add") {
      var paths = []
      try { paths = JSON.parse(argument) } catch (e) {}
      if (!Array.isArray(paths) || !put(paths.map(function(path) { return { kind: "file", value: path } })))
        return "error: nothing to put on the shelf"
    } else return "error: no such command"
    return "ok"
  }
}
