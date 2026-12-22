import QtQuick
import "../../core/Config.js" as Config

// A second thought before a window closes: its key has to be pressed twice,
// or held. Hyprland does it (libexec/hyprland.lua), so it holds without the
// shell; here is only what the user is told.
Item {
  id: root

  required property var service
  readonly property var compositor: service.compositor
  readonly property string mode: Config.guardMode(service.config)
  readonly property bool all: Config.guardAll(service.config)
  readonly property var apps: Config.guardApps(service.config)
  readonly property bool guarding: all || apps.length > 0

  function setApp(appId, on) {
    var next = apps.filter(function(one) { return one !== appId })
    service.setValue("guard", "apps", on ? next.concat([appId]) : next)
  }

  // All in one, so that it is never half of a change.
  readonly property var wanted: {
    if (!guarding) return null
    var map = {}
    apps.forEach(function(appId) { map[appId] = true })
    return { mode: mode, all: all, apps: map }
  }
  onWantedChanged: compositor.guard = wanted
  Component.onCompleted: compositor.guard = wanted
  Component.onDestruction: compositor.guard = null

  Connections {
    target: root.compositor
    function onGuarding(mode, appId) {
      root.service.run(["omarchy-osd", "-i", "󰦝", "-m", root.service.t("guard." + mode).arg(root.service.programName(appId)).slice(0, 120), "-d", "1500"])
    }
  }
}
