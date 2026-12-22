.pragma library

// Batteries of mice, headphones, controllers and the like, as plain rows
// { key, name, glyph, percent, charging }.

// Kinds by UPower's names, without the machine's own battery and its plug.
var GLYPHS = {
  Mouse: "󰍽", Keyboard: "󰌌", Phone: "󰄜", MediaPlayer: "󰝚", Tablet: "󰓶", GamingInput: "󰊗", Pen: "󰏪", Touchpad: "󰟸",
  Headset: "󰋎", Headphones: "󰋋", Speakers: "󰓃", OtherAudio: "󰓃", RemoteControl: "󰑔", Wearable: "󰖉", Monitor: "󰍹"
}
var OWN = ["LinePower", "Ups", "Computer"]
var KINDS = Object.keys(GLYPHS).concat(OWN)
var STATES = ["Charging", "Discharging", "Empty", "FullyCharged", "PendingCharge", "PendingDischarge"]

function belongs(device) {
  return device.powerSupply !== true && OWN.indexOf(device.kind) === -1 && isFinite(device.percent)
    // Until a device has answered, it seems empty.
    && !(device.percent <= 0 && device.state === "Unknown")
}

function rows(devices) {
  return devices.filter(belongs).map(function(device) {
    return {
      key: String(device.path), name: String(device.name || "").trim().slice(0, 100), glyph: GLYPHS[device.kind] || "󰂯",
      percent: Math.max(0, Math.min(100, Math.round(device.percent))),
      charging: device.state === "Charging" || device.state === "FullyCharged" || device.state === "PendingCharge"
    }
  }).sort(function(a, b) { return a.percent - b.percent || (a.name < b.name ? -1 : 1) })
}

// Who to warn about now. `warned` is the keys warned about so far; one that
// has been charged, or is clearly above the limit again, may warn once more.
function check(warned, devices, limit) {
  var next = {}
  var alerts = []
  devices.forEach(function(device) {
    var low = limit > 0 && !device.charging && device.percent <= limit
    if (low && !warned[device.key]) alerts.push(device)
    if (low || (warned[device.key] && !device.charging && device.percent < limit + 5)) next[device.key] = true
  })
  // One that is out of reach for a while is still the same battery.
  for (var key in warned)
    if (warned[key] && !devices.some(function(device) { return device.key === key })) next[key] = true
  return { warned: next, alerts: alerts }
}

function batteryGlyph(percent, charging) {
  if (charging) return "󰂄"
  var steps = ["󰂎", "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"]
  return steps[Math.round(percent / 10)]
}
