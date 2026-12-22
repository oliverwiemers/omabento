import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../core/Registry.js" as Registry

// One thing under way, beside Omabento's icon in the bar: the timer's clock,
// how many downloads, the line being sung. A click opens its tool, and the
// right button pauses what can be paused.
WidgetButton {
  id: root

  // A tool's id, one of service.activities.
  required property string activity
  required property var service

  signal opened()

  readonly property var timer: service ? service.timer : null
  readonly property var music: service ? service.music : null
  readonly property string glyph: Registry.tool(activity).glyph
  readonly property bool wide: activity === "music" && !vertical
  readonly property bool level: wide && !!music && music.bar === "level"
  readonly property string words: wide && music ? music.words : ""

  // A bar at the side has room for the icon only.
  text: vertical ? glyph
    : activity === "timer" ? (timer ? timer.readout : "")
    : activity === "downloads" ? glyph + " " + Commons.I18n.formatNumber(service.downloads ? service.downloads.running.length : 0, 0)
    : activity === "music" ? "" : glyph + " …"
  hasVisualContent: true
  labelVisible: !wide
  horizontalMargin: 5
  // As wide for every line of a song, or its neighbours would keep moving.
  fixedWidth: level ? Style.space(76) : wide ? Style.space(240) : -1
  dimmed: activity === "timer" ? !!timer && !timer.running : activity === "music" && !!music && !music.playing
  tooltipText: !service ? "" : activity === "timer" ? (timer ? timer.summary : "") + "\n" + service.t("bar.rightClick")
    : activity === "music" ? (music ? [music.title, music.artist].filter(function(part) { return part !== "" }).join(" · ") : "") + "\n" + service.t("bar.rightClick")
    : activity === "downloads" ? service.tn("downloads.running", service.downloads ? service.downloads.running.length : 0)
        .arg(Commons.I18n.formatNumber(service.downloads ? service.downloads.running.length : 0, 0))
    : service.t(activity + ".working")

  onPressed: function(mouseButton) {
    if (mouseButton !== Qt.RightButton) root.opened()
    else if (activity === "timer" && timer) timer.toggle()
    else if (activity === "music" && music) music.toggle()
    else root.opened()
  }

  Text {
    visible: root.wide && !root.level
    anchors.fill: parent
    anchors.leftMargin: root.scaledHorizontalMargin
    anchors.rightMargin: root.scaledHorizontalMargin
    textFormat: Text.PlainText
    text: root.words
    elide: Text.ElideRight
    horizontalAlignment: Text.AlignRight
    verticalAlignment: Text.AlignVCenter
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: root.fontSize
    renderType: Text.NativeRendering
    scale: root.pressScale
  }
  LevelBars {
    visible: root.level
    anchors.centerIn: parent
    width: parent.width - root.scaledHorizontalMargin * 2
    height: Math.round(parent.height * 0.6)
    count: 18
    levels: visible ? root.music.levels : []
    color: root.foreground
    scale: root.pressScale
  }
}
