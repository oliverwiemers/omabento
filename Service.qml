import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "core"
import "core/Registry.js" as Registry
import "core/Config.js" as Config
import "core/Files.js" as Files
import "core/Actions.js" as Actions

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

  // The system's own, whatever else is on the PATH. dev/look puts another here.
  property string python: "/usr/bin/python3"
  function program(name, args) { return [python, "-I", libexec + "/" + name].concat(args) }
  function helper(args) { return program("helper.py", args) }
  function system(args) { return program("system.py", args) }
  function clipboardCommand(args) { return ["bash", libexec + "/clipboard.sh"].concat(args) }
  // What a command prints, or nothing if that is more than `bytes`.
  function capped(bytes, command) { return ["bash", libexec + "/capped.sh", String(bytes)].concat(command) }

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
  // folders come first, and reading and watching after them. What is in them is
  // nobody else's business, also when they were there before.
  property bool ready: false
  // { config, data, state, unsaved }: which of them private.py found the user's
  // alone. Nothing is saved in the others; see core/StoredFile.qml.
  property var fit: ({})
  function storage(verb) { return program("private.py", [verb, configDir, dataDir, stateDir]) }
  function checkStorage() {
    if (checker.running) checker.again = true
    else checker.running = true
  }
  Process {
    id: checker
    property bool again: false
    running: true
    command: root.storage("close")
    stdout: StdioCollector {
      onStreamFinished: {
        var found = null
        try { found = JSON.parse(text) } catch (e) {}
        root.fit = found || ({})
      }
    }
    onExited: {
      root.ready = true
      if (!again) return
      again = false
      Qt.callLater(root.checkStorage)
    }
  }

  // Copies of what someone else had changed at the same time, for the box to
  // say so until they are gone.
  readonly property var kept: Array.isArray(fit.kept) ? fit.kept : []
  function discard(path) { discarder.command = ["gio", "trash", "--", path]; discarder.running = true }
  Process { id: discarder; onExited: root.checkStorage() }

  // The files that couldn't be saved, for the box to say so.
  property var unsaved: []
  function saved(path, done) {
    var others = unsaved.filter(function(other) { return other !== path })
    if (!done) others.push(path)
    if (others.join("\n") !== unsaved.join("\n")) unsaved = others
  }
  // A folder that can't be saved in, before anything is lost, or else a file.
  readonly property string unsavable: !ready ? "" : fit.config !== true ? configDir : fit.data !== true ? dataDir
    : fit.state !== true || fit.unsaved !== true ? stateDir : unsaved.length > 0 ? unsaved[0] : ""

  readonly property string configPath: configDir + "/config.json"
  StoredFile { id: configFile; service: root; folder: "config"; slot: "config"; path: root.ready ? root.configPath : "" }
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
  // Whether the omabento command is linked: { state, path, found }, see
  // libexec/command.sh, or null before anyone asked.
  property var commandLink: null
  function linkCommand(verb) {
    if (linker.running) return
    linker.command = ["bash", libexec + "/command.sh", verb]
    linker.running = true
  }
  Process {
    id: linker
    stdout: StdioCollector {
      onStreamFinished: { try { root.commandLink = JSON.parse(text) } catch (e) {} }
    }
    onExited: if (command[2] !== "status") Qt.callLater(root.linkCommand, "status")
  }

  function setTool(id, on) {
    // What it left with other programs goes with it.
    var item = toolServices[id]
    if (!on && !configBroken && item && typeof item.retire === "function") item.retire()
    return setValue("tools", id, on)
  }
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
  readonly property var music: toolServices.music || null
  readonly property var keys: toolServices.keys || null
  readonly property var radial: toolServices.radial || null
  readonly property var switcher: toolServices.switcher || null
  readonly property var guard: toolServices.guard || null
  readonly property var wipe: toolServices.wipe || null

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

  // --- what is going on, for the bar ---------------------------------------

  // Each of these changes only when it begins and ends, so what the bar shows
  // for it stays put while its numbers move.
  readonly property bool timing: !!timer && timer.active
  readonly property bool loading: !!downloads && downloads.running.length > 0
  readonly property bool cleaning: !!cleanup && cleanup.working
  readonly property bool uninstalling: !!uninstall && uninstall.working
  readonly property bool sounding: !!music && music.inBar

  // The tools with something under way.
  readonly property var activities: [["music", sounding], ["cleanup", cleaning], ["uninstall", uninstalling], ["downloads", loading], ["timer", timing]]
    .filter(function(entry) { return entry[1] }).map(function(entry) { return entry[0] })

  // What Hyprland does for the keys and the close guard.
  readonly property Compositor compositor: Compositor { service: root }

  // --- actions -------------------------------------------------------------

  // What a key, a place in the radial menu or `omabento run` sets off; see
  // core/Actions.js.
  function action(id) {
    var found = Actions.find(id)
    return found && (!found.tool || toolEnabled(found.tool)) ? found : null
  }
  function actionName(id) {
    var found = Actions.find(id)
    return !found ? String(id) : found.key !== "" ? t(found.key) : found.detail
  }

  // `held`: the key that did it is still down, and tells when it is up.
  function perform(id, held) {
    var found = action(id)
    if (!found) return false
    if (found.page) return toggle(found.page)
    if (found.lua) run(["hyprctl", "eval", found.lua])
    else if (found.command) run(found.command)
    else if (id === "box") return toggle("home")
    else if (id === "switcher" && switcher) switcher.step(1, held === true)
    else if (id === "radial" && radial) radial.toggle(held === true)
    else if (id === "shelf" && shelf) shelf.toggle()
    else if (id === "wipe" && wipe) wipe.start(0)
    else if (id === "timer.toggle" && timer) timer.command("toggle", "-")
    else return false
    return true
  }

  // --- programs ------------------------------------------------------------

  // The desktop entry of a window's class, which is not always spelled alike.
  function desktopEntry(appId) { return appId ? DesktopEntries.heuristicLookup(appId) : null }
  function programName(appId) {
    var entry = desktopEntry(appId)
    return entry && entry.name ? entry.name : String(appId || "")
  }
  function programIcon(appId) {
    var entry = desktopEntry(appId)
    return Quickshell.iconPath(entry && entry.icon ? entry.icon : String(appId || ""), true)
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

  // In Omarchy's own terminal window, where the user sees what comes and
  // confirms it. The command is ours, never put together.
  function install(command) { closeThen(function() { root.run(["omarchy-launch-floating-terminal-with-presentation", command]) }) }

  // Notification text can carry markup, and what a user calls a timer
  // shouldn't become any. Titles are ours; a body that starts with "-" would be
  // taken for an option.
  function notify(glyph, title, body, sticky) {
    var plain = String(body).slice(0, 300).replace(/^-.*/, "“$&”").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    run(["omarchy-notification-send", "--app-name", "Omabento", "-g", glyph, "-u", "normal"]
      .concat(sticky ? ["--sticky"] : []).concat([title, plain]))
  }

  // --- the omabento command ------------------------------------------------
  //
  // An answer that starts with "error: " makes bin/omabento fail. Whatever runs
  // as this user can call these, so none of them takes a command or keys to
  // press, or deletes more than what lies on the shelf.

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

    function act(id: string): string {
      return Actions.isFixed(id) && root.perform(id, false) ? "ok" : "error: no such action, or its tool is switched off"
    }

    function actions(): string {
      return JSON.stringify(Actions.choices(root.toolEnabled).map(function(action) { return { id: action.id, name: root.actionName(action.id) } }))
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
      if (text.length > 100000) return "error: that is too long for a note"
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
