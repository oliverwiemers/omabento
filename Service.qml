import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "core"
import "core/Registry.js" as Registry
import "core/Config.js" as Config
import "core/Files.js" as Files

// The one Omabento per shell: its config, its strings, the tools' background
// halves and the omabento command's IPC. Every monitor's bar has a widget of
// its own that shows what is here.
//
// A tool that is switched off isn't loaded, and one with nothing to do runs
// no timer and no process.
Item {
  id: root

  readonly property string pluginId: "io.github.oliverwiemers.omabento"

  // Set by the shell.
  property var shell: null
  property var manifest: null
  property string omarchyPath: Quickshell.env("OMARCHY_PATH") || ""

  // --- places --------------------------------------------------------------

  function xdg(variable, fallback) {
    var given = String(Quickshell.env(variable) || "")
    return (given.charAt(0) === "/" ? given : Quickshell.env("HOME") + fallback) + "/omabento"
  }

  readonly property string configDir: xdg("XDG_CONFIG_HOME", "/.config")
  readonly property string dataDir: xdg("XDG_DATA_HOME", "/.local/share")
  readonly property string stateDir: xdg("XDG_STATE_HOME", "/.local/state")
  readonly property string libexec: String(Qt.resolvedUrl("libexec")).replace(/^file:\/\//, "")

  function shortPath(path) {
    var home = Quickshell.env("HOME") + "/"
    return path.indexOf(home) === 0 ? "~/" + path.slice(home.length) : path
  }

  function helper(args) { return ["python3", "-I", libexec + "/helper.py"].concat(args) }
  function system(args) { return ["python3", "-I", libexec + "/system.py"].concat(args) }
  function clipboardCommand(args) { return ["bash", libexec + "/clipboard.sh"].concat(args) }

  // --- words ---------------------------------------------------------------

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function t(key) { return strings.t(key) }
  function tn(key, count) { return strings.tn(key, count) }
  function sizeText(bytes) {
    var parts = Files.size(bytes)
    return I18n.formatNumber(parts.value, parts.decimals) + " " + parts.unit
  }

  // --- config --------------------------------------------------------------

  // A file put into a folder that isn't there yet would go unnoticed, so the
  // folder comes first, and reading and watching after it.
  property bool ready: false
  Process {
    running: true
    command: ["mkdir", "-p", "--", root.configDir]
    onExited: root.ready = true
  }

  readonly property string configPath: configDir + "/config.json"
  StoredFile { id: configFile; path: root.ready ? root.configPath : "" }
  readonly property var parsedConfig: Config.parse(configFile.text)
  readonly property var config: parsedConfig.config
  // A file with a typo in it is left alone until it reads again.
  readonly property bool configBroken: parsedConfig.error

  function setValue(section, key, value) {
    if (configBroken) return false
    configFile.write(Config.serialize(Config.withValue(config, section, key, value)))
    return true
  }

  function toolEnabled(id) { return Config.toolEnabled(config, id) }
  function setTool(id, on) { return setValue("tools", id, on) }
  readonly property var enabledTools: Registry.TOOLS.filter(function(tool) { return root.toolEnabled(tool.id) })

  // --- the tools' background halves ----------------------------------------

  property var toolServices: ({})
  readonly property var timer: toolServices.timer || null
  readonly property var notes: toolServices.notes || null
  readonly property var snippets: toolServices.snippets || null
  readonly property var links: toolServices.links || null
  readonly property var shelf: toolServices.shelf || null
  readonly property var downloads: toolServices.downloads || null
  readonly property var cleanup: toolServices.cleanup || null
  readonly property var uninstall: toolServices.uninstall || null
  readonly property var audio: toolServices.audio || null
  readonly property var devices: toolServices.devices || null

  function registerTool(id, item) {
    var next = ({})
    for (var key in toolServices) next[key] = toolServices[key]
    if (item) next[id] = item
    else delete next[id]
    toolServices = next
  }

  Repeater {
    model: Registry.TOOLS

    delegate: Loader {
      required property var modelData
      readonly property bool wanted: root.ready && modelData.service !== "" && root.toolEnabled(modelData.id)

      function sync() {
        if (wanted) setSource(Qt.resolvedUrl(modelData.service), { service: root })
        else source = ""
      }

      onWantedChanged: sync()
      Component.onCompleted: sync()
      onItemChanged: root.registerTool(modelData.id, item)
    }
  }

  // --- the panel -----------------------------------------------------------

  // The widget whose panel is open; there is one widget per monitor.
  property var openWidget: null
  // The page the next panel opens on.
  property string requestedPage: ""

  function validPage(page) {
    return page === "home" || page === "settings" || (Registry.tool(page) !== null && toolEnabled(page))
  }

  function open(page) {
    var target = page === "" ? "home" : page
    if (!validPage(target)) return false
    if (openWidget) {
      openWidget.show(target)
      return true
    }
    requestedPage = target
    var opened = !!shell && shell.summon(pluginId, "{}") === true
    if (!opened) requestedPage = ""
    return opened
  }

  function close() { if (openWidget) openWidget.close() }

  function toggle(page) {
    if (openWidget && (page === "" || openWidget.page === page)) {
      close()
      return true
    }
    return open(page)
  }

  // --- running things ------------------------------------------------------

  function run(command) { Quickshell.execDetached(command) }

  // Shows a file in its folder, in whichever file manager is in charge.
  function reveal(path) {
    // Percent-encoded, a quote is all that could end the string early.
    var url = Files.toUrl(path).replace(/'/g, "%27")
    run(["gdbus", "call", "--session", "--dest", "org.freedesktop.FileManager1", "--object-path", "/org/freedesktop/FileManager1",
      "--method", "org.freedesktop.FileManager1.ShowItems", "['" + url + "']", ""])
  }

  // Once the panel has faded out and the window behind it has the keyboard.
  function closeThen(action) {
    close()
    afterClose.action = action
    afterClose.restart()
  }

  Timer {
    id: afterClose
    property var action: null
    interval: 250
    onTriggered: {
      var next = action
      action = null
      if (next) next()
    }
  }

  // Notification text can carry markup, and what a user calls a timer
  // shouldn't become any. Titles are ours; bodies must not start with "-".
  function notify(glyph, title, body, sticky) {
    var plain = String(body).slice(0, 300).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    run(["omarchy-notification-send", "--app-name", "Omabento", "-g", glyph, "-u", "normal"]
      .concat(sticky ? ["--sticky"] : []).concat([title, plain]))
  }

  // --- the omabento command ------------------------------------------------
  //
  // An answer that starts with "error: " makes bin/omabento fail.

  ShellIpc {
    target: "omabento"

    function open(page: string): string { return root.open(page) ? "ok" : "error: no such page" }
    function toggle(page: string): string { return root.toggle(page) ? "ok" : "error: no such page" }
    function close(): string { root.close(); return "ok" }

    function tools(): string {
      return JSON.stringify(Registry.toolIds().map(function(id) {
        return { id: id, name: root.t("tool." + id + ".name"), enabled: root.toolEnabled(id) }
      }))
    }

    function setTool(id: string, on: string): string {
      if (!Registry.tool(id)) return "error: no such tool"
      return root.setTool(id, on === "true") ? "ok" : "error: config.json can't be read"
    }

    function timer(command: string, argument: string): string {
      return root.timer ? root.timer.command(command, argument) : "error: the timer is switched off"
    }

    function shelf(command: string, argument: string): string {
      return root.shelf ? root.shelf.command(command, argument) : "error: the shelf is switched off"
    }

    function clean(text: string): string {
      return root.links ? root.links.cleaned(text) : "error: links is switched off"
    }

    function cleanClipboard(): string {
      if (!root.links) return "error: links is switched off"
      root.links.cleanClipboard()
      return "ok"
    }

    function note(text: string): string {
      if (!root.notes) return "error: notes is switched off"
      return root.notes.add(text) ? "ok" : "error: nothing to note"
    }

    function snippets(): string {
      if (!root.snippets) return "error: snippets is switched off"
      return JSON.stringify(root.snippets.list.map(function(entry) { return entry.name }))
    }

    function snippet(name: string): string {
      return root.snippets ? root.snippets.pasteNamed(name) : "error: snippets is switched off"
    }
  }
}
