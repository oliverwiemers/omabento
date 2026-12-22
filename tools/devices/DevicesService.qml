import QtQuick
import Quickshell.Io
import Quickshell.Services.UPower
import "../../core/Config.js" as Config
import "Model.js" as Model

// Warns once when the battery of a mouse, a headset or a controller runs low,
// and switches Bluetooth off while the computer sleeps, if that is asked for.
// UPower and logind report changes; nothing is asked for in between.
Item {
  id: root

  required property var service

  readonly property int limit: Config.devicesLimit(service.config)
  readonly property bool sleepOff: Config.devicesSleepOff(service.config)
  function setLimit(percent) { service.setValue("devices", "warnAt", percent) }
  function setSleepOff(on) { service.setValue("devices", "bluetoothOffAsleep", on) }

  function nameOf(names, enumeration, value) {
    return names.filter(function(name) { return enumeration[name] === value })[0] || "Unknown"
  }

  property var readings: UPower.devices.values.filter(function(device) { return device && device.ready }).map(function(device) {
    return {
      path: device.nativePath, name: device.model, kind: root.nameOf(Model.KINDS, UPowerDeviceType, device.type), powerSupply: device.powerSupply,
      percent: device.percentage * 100, state: root.nameOf(Model.STATES, UPowerDeviceState, device.state)
    }
  })
  readonly property var list: Model.rows(readings)
  property var warned: ({})

  onListChanged: settled.restart()
  onLimitChanged: settled.restart()

  // A device that has just connected may take a moment to say how full it is.
  Timer {
    id: settled
    interval: 3000
    onTriggered: root.look()
  }

  function look() {
    var result = Model.check(warned, list, limit)
    warned = result.warned
    result.alerts.forEach(function(device) {
      service.notify("󰂃", service.t("devices.low"),
        service.t("devices.lowBody").arg(device.name !== "" ? device.name : service.t("devices.unnamed")).arg(device.percent), false)
    })
  }

  Process {
    running: root.sleepOff
    // It ends with the shell, however that ends.
    command: ["setpriv", "--pdeathsig", "TERM", "bash", root.service.libexec + "/bluetooth-sleep.sh"]
  }
}
