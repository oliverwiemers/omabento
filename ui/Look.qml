import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../core/Time.js" as Time

// The colors, the font and the words of everything Omabento draws. What it
// holds takes it as `hub`.
Item {
  property var service: null
  property string fontFamily: Style.font.family

  readonly property color fg: Commons.Color.popups.text
  readonly property color dim: Util.mix(Commons.Color.popups.text, Commons.Color.popups.background, 0.35)
  readonly property color accent: Commons.Color.accent
  readonly property color urgent: Commons.Color.urgent

  // Something is on its way out of here on the pointer.
  property bool dragging: false

  function t(key) { return service ? service.t(key) : key }
  function tn(key, count) { return service ? service.tn(key, count) : key }
  function number(value, decimals) { return Commons.I18n.formatNumber(value, decimals || 0) }
  function size(bytes) { return service ? service.sizeText(bytes) : "" }
  // Both in milliseconds.
  function ago(moment, now) {
    var age = Time.age(moment, now)
    if (!age) return Qt.locale(Commons.I18n.formatLocale).toString(new Date(moment), "d MMM yyyy")
    var words = tn(age.key, age.count)
    return age.count > 0 ? words.arg(number(age.count)) : words
  }
}
