import QtQuick
import qs.Commons

// Text as it is, never as markup: process names, notes and links come from
// elsewhere.
Text {
  required property var hub
  property bool dimmed: false

  textFormat: Text.PlainText
  color: dimmed ? hub.dim : hub.fg
  font.family: hub.fontFamily
  font.pixelSize: Style.font.body
  elide: Text.ElideRight
}
