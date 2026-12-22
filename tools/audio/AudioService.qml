import QtQuick
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.Commons as Commons
import "../../core/Config.js" as Config
import "Model.js" as Model

// Keeps the sound on the favourite speakers and microphone: whenever a device
// comes or goes, the first in the user's list that is connected takes over.
// Picking another one by hand holds until the next change.
//
// WirePlumber has priorities of its own, but remembers the last choice above
// them, so an order written there would lose to it.
Item {
  id: root

  required property var service

  readonly property bool auto: Config.audioAuto(service.config)
  readonly property var orders: ({ outputs: Config.audioOrder(service.config, "outputs"), inputs: Config.audioOrder(service.config, "inputs") })
  // The page is open and wants to see changes.
  property bool watched: false
  readonly property bool working: auto || watched

  // What is connected, as plain values: PipeWire deletes a node when its
  // device goes, and a row that still held one would take the shell along.
  property var outputs: []
  property var inputs: []
  property string currentOutput: ""
  property string currentInput: ""
  property var availability: ({})

  function rows(kind) { return Model.rows(orders[kind], root[kind]) }

  function setAuto(on) {
    // From here on the list is the user's, with everything it shows.
    if (on && !configured()) saveOrders(Model.saved(rows("outputs")), Model.saved(rows("inputs")))
    service.setValue("audio", "auto", on)
  }
  function configured() { return orders.outputs.length > 0 || orders.inputs.length > 0 }
  function saveOrders(outputs, inputs) {
    service.setValue("audio", "outputs", outputs)
    service.setValue("audio", "inputs", inputs)
  }

  function move(kind, name, delta) {
    var next = Model.moved(rows(kind), name, delta)
    if (next) service.setValue("audio", kind, next)
    return next !== null
  }
  function forget(kind, name) { service.setValue("audio", kind, Model.without(rows(kind), name)) }

  // Omarchy's own commands: they take the programs playing along.
  function use(kind, row) {
    if (row.id < 0) return
    service.run([kind === "outputs" ? "omarchy-audio-output-set-default" : "omarchy-audio-input-set-default", String(row.id), row.name])
  }

  // --- what is connected ---------------------------------------------------

  property var pipewire: Pipewire
  readonly property var nodes: working && pipewire.nodes ? pipewire.nodes.values : []
  onNodesChanged: settle.restart()
  onAvailabilityChanged: settle.restart()
  onWorkingChanged: if (working) look()

  // A dock brings several devices at once, and a device several nodes. Only
  // the page can show them as they come.
  Timer { id: settle; interval: root.auto ? 700 : 50; onTriggered: root.read() }

  function read() {
    // What `asking` finds out comes back here.
    if (!working || looker.asking) return
    var names = nodes.map(function(node) { return node ? String(node.name) : "" })
    var found = { outputs: [], inputs: [] }
    nodes.forEach(function(node) {
      if (!node || !node.audio || node.isStream) return
      var name = String(node.name || "")
      if (name === "" || root.availability[name] === false) return
      if (Commons.AudioNodes.isShellLevelMeter(name) || Commons.AudioNodes.platformHides(name, names)) return
      var label = Model.label(node.nickname, node.description, name)
      found[node.isSink ? "outputs" : "inputs"].push({
        id: node.id, name: name, label: label, glyph: node.isSink ? Model.outputGlyph(name, label) : Model.inputGlyph(name, label)
      })
    })
    readCurrent()
    outputs = found.outputs
    inputs = found.inputs
    apply()
  }

  function readCurrent() {
    currentOutput = pipewire.defaultAudioSink ? String(pipewire.defaultAudioSink.name) : ""
    currentInput = pipewire.defaultAudioSource ? String(pipewire.defaultAudioSource.name) : ""
  }
  Connections {
    target: root.working ? Pipewire : null
    function onDefaultAudioSinkChanged() { root.readCurrent() }
    function onDefaultAudioSourceChanged() { root.readCurrent() }
  }

  // Unplugged sockets are nodes as well; only the sound server knows.
  function look() {
    readCurrent()
    settle.restart()
    if (looker.running) return
    looker.asking = true
    looker.running = true
  }
  Process {
    id: looker
    property bool asking: false
    command: root.service.capped(200000, ["bash", "-c", "omarchy-audio-sink-availability; omarchy-audio-sink-availability sources"])
    stdout: StdioCollector {
      onStreamFinished: {
        looker.asking = false
        root.availability = Model.parseAvailability(text)
      }
    }
  }
  Process {
    running: root.working
    environment: ({ LC_ALL: "C" })
    command: ["setpriv", "--pdeathsig", "TERM", "pactl", "subscribe"]
    stdout: SplitParser { onRead: function(line) { if (/ on card /.test(line)) plugged.restart() } }
  }
  Timer { id: plugged; interval: 500; onTriggered: root.look() }

  // --- the favourite takes over --------------------------------------------

  // What was connected, and in which order, when it was last seen to.
  property var applied: ({ outputs: "", inputs: "" })

  onOrdersChanged: settle.restart()

  function apply() {
    if (!auto) {
      applied = { outputs: "", inputs: "" }
      return
    }
    readCurrent()
    var next = {}
    ;["outputs", "inputs"].forEach(function(kind) {
      var here = root[kind]
      next[kind] = Model.signature(here) + "\n\n" + orders[kind].map(function(entry) { return entry.name }).join("\n")
      if (next[kind] === applied[kind]) return
      var best = Model.preferred(orders[kind], here)
      if (best && orders[kind].length > 0 && best.name !== (kind === "outputs" ? currentOutput : currentInput)) use(kind, best)
    })
    applied = next
  }
}
