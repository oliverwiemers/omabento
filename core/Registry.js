.pragma library

// Every tool in the box. A tool is a folder under tools/ with a view and,
// when it has work to do while the panel is closed, a service. Its name and
// one-line description are the strings tool.<id>.name and tool.<id>.about.
var TOOLS = [
  { id: "timer", glyph: "󰔛", view: "tools/timer/TimerView.qml", service: "tools/timer/TimerService.qml" },
  { id: "notes", glyph: "󱇗", view: "tools/notes/NotesView.qml", service: "tools/notes/NotesService.qml" },
  { id: "snippets", glyph: "󰅍", view: "tools/snippets/SnippetsView.qml", service: "tools/snippets/SnippetsService.qml" },
  { id: "links", glyph: "󰌹", view: "tools/links/LinksView.qml", service: "tools/links/LinksService.qml" },
  { id: "shelf", glyph: "󱊔", view: "tools/shelf/ShelfView.qml", service: "tools/shelf/ShelfService.qml" },
  { id: "downloads", glyph: "󰇚", view: "tools/downloads/DownloadsView.qml", service: "tools/downloads/DownloadsService.qml" },
  { id: "processes", glyph: "󰐰", view: "tools/processes/ProcessesView.qml", service: "" },
  { id: "ports", glyph: "󰈀", view: "tools/ports/PortsView.qml", service: "" },
  { id: "cleanup", glyph: "󰃢", view: "tools/cleanup/CleanupView.qml", service: "tools/cleanup/CleanupService.qml" },
  { id: "uninstall", glyph: "󱧙", view: "tools/uninstall/UninstallView.qml", service: "tools/uninstall/UninstallService.qml" },
  { id: "audio", glyph: "󰓃", view: "tools/audio/AudioView.qml", service: "tools/audio/AudioService.qml" },
  { id: "devices", glyph: "󰦋", view: "tools/devices/DevicesView.qml", service: "tools/devices/DevicesService.qml" },
  { id: "music", glyph: "󰝚", view: "tools/music/MusicView.qml", service: "tools/music/MusicService.qml" },
  { id: "keys", glyph: "󰍽", view: "tools/keys/KeysView.qml", service: "tools/keys/KeysService.qml" },
  { id: "taphold", glyph: "󰵷", view: "tools/taphold/TapHoldView.qml", service: "" },
  { id: "radial", glyph: "󰞰", view: "tools/radial/RadialView.qml", service: "tools/radial/RadialService.qml" },
  { id: "switcher", glyph: "󰖲", view: "tools/switcher/SwitcherView.qml", service: "tools/switcher/SwitcherService.qml" },
  { id: "guard", glyph: "󰦝", view: "tools/guard/GuardView.qml", service: "tools/guard/GuardService.qml" },
  { id: "wipe", glyph: "󰫠", view: "tools/wipe/WipeView.qml", service: "tools/wipe/WipeService.qml" }
]

// What Omarchy already does, one press away. Each runs once the panel is
// gone, so a screenshot never shows it.
var SHORTCUTS = [
  { id: "clipboard", glyph: "󱣺", command: ["omarchy-menu-clipboard"] },
  { id: "screenshot", glyph: "󰹑", command: ["omarchy-capture-screenshot"] },
  { id: "record", glyph: "󰑋", command: ["bash", "-c", "omarchy-capture-screenrecording --stop-recording || omarchy-menu toggle trigger.capture.screenrecord"] },
  { id: "ocr", glyph: "󱄽", command: ["omarchy-capture-text"] },
  { id: "qr", glyph: "󰐳", command: ["omarchy-capture-qr"] },
  { id: "color", glyph: "󰈊", command: ["bash", "-c", "pkill hyprpicker || hyprpicker -a"] },
  { id: "awake", glyph: "󰅶", command: ["omarchy-toggle-idle"] },
  { id: "nightlight", glyph: "󰖔", command: ["omarchy-toggle-nightlight"] }
]

function tool(id) {
  for (var i = 0; i < TOOLS.length; i++)
    if (TOOLS[i].id === id) return TOOLS[i]
  return null
}

function toolIds() {
  return TOOLS.map(function(entry) { return entry.id })
}
