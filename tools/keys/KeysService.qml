import QtQuick
import "../../core/Binds.js" as Binds
import "../../core/Config.js" as Config
import "Model.js" as Model

// Mouse buttons and key combinations, and what each of them does. Hyprland
// has the keys (core/Compositor.qml) and tells when one is pressed.
Item {
  id: root

  required property var service
  readonly property var compositor: service.compositor
  readonly property var list: Model.parse(Config.keysList(service.config))

  // The action the page is to ask a key for as soon as it opens.
  property string requested: ""

  function save(entry, former) { return service.setValue("keys", "list", Model.withEntry(list, entry, former)) }
  function remove(name) { return service.setValue("keys", "list", Model.without(list, name)) }

  // "Super + Tab", or for a mouse button "Super + Side button".
  function label(entry) {
    var button = Binds.button(entry.trigger)
    if (!button) return entry.label || entry.trigger
    var known = button >= 274 && button <= 276
    var words = service.t(known ? "keys.button." + button : "keys.button.other")
    return Binds.modLabels(entry.trigger).concat([known ? words : words.arg(button - 271)]).join(" + ")
  }

  // The keys an action has, in words.
  function labelsFor(action) {
    return list.filter(function(entry) { return entry.action === action }).map(label)
  }

  // Whether a key press or a mouse button is one of an action's own triggers.
  function isFor(action, found) {
    return !!found && list.some(function(entry) { return entry.action === action && entry.trigger === found.trigger })
  }

  // Who else answers to this trigger.
  function users(entry) { return Binds.users(compositor.binds, entry.trigger, entry.code) }

  function sync() {
    compositor.keys = list.filter(function(entry) { return service.action(entry.action) !== null }).map(function(entry) {
      return {
        name: entry.name, trigger: entry.trigger, code: entry.code, replace: entry.replace,
        held: Model.held(entry), follow: entry.action === "radial", description: service.actionName(entry.action)
      }
    })
  }
  onListChanged: sync()
  Component.onCompleted: sync()
  Component.onDestruction: compositor.keys = []

  function entry(name) { return list.filter(function(one) { return one.name === name })[0] || null }

  Connections {
    target: root.service
    // An action goes with its tool.
    function onEnabledToolsChanged() { root.sync() }
  }
  Connections {
    target: root.compositor
    function onPressed(name) {
      var pressed = root.entry(name)
      if (pressed) root.service.perform(pressed.action, Model.held(pressed) || pressed.action === "radial")
    }
    function onReleased(name) {
      var released = root.entry(name)
      if (!released) return
      if (released.action === "switcher" && root.service.switcher) root.service.switcher.released()
      if (released.action === "radial" && root.service.radial) root.service.radial.released()
    }
  }
}
