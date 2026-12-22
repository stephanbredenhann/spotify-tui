// Plain text on the grid. Song data is untrusted, so never rich text.
import QtQuick

Text {
  required property var tui
  textFormat: Text.PlainText
  color: tui.fg
  font.family: tui.font
  font.pixelSize: tui.size
  height: tui.ch
  verticalAlignment: Text.AlignVCenter
}
