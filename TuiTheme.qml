// The one place the terminal look gets its colors, font and grid from.
// Everything comes from Omarchy's theme, so a theme switch restyles it live.
import QtQuick
import qs.Commons
import qs.Commons as Commons

Item {
  id: tui
  visible: false

  property string font: Style.font.family
  property int size: Style.font.body

  readonly property color bg: Commons.Color.background
  readonly property color fg: Commons.Color.popups.text
  readonly property color accent: Commons.Color.accent
  readonly property color muted: Commons.Color.muted
  readonly property color warning: Commons.Color.warning
  readonly property color dim: Util.alpha(fg, 0.7)     // secondary text
  readonly property color line: Util.alpha(fg, 0.3)     // frames and empty gauge cells
  readonly property int lineWidth: Math.max(1, Style.normalBorderWidth)

  // One character cell.
  readonly property real cw: metrics.advanceWidth / 20
  readonly property int ch: Math.ceil(fm.height)

  FontMetrics { id: fm; font.family: tui.font; font.pixelSize: tui.size }
  TextMetrics { id: metrics; font: fm.font; text: "00000000000000000000" }
}
