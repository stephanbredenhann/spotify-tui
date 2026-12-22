// A progress line made of characters: ━━━━━━──────. Click or drag to set it.
import QtQuick
import "Tui.js" as Tui

Item {
  id: gauge
  required property var tui
  property int cols: 20
  property real value: 0              // 0..1
  property string full: "━"
  property string empty: "─"
  property color fillColor: tui.accent
  property color emptyColor: tui.line
  property bool interactive: false
  property bool live: false           // report while dragging, not only on release

  readonly property bool dragging: area.pressed
  readonly property bool hovering: area.containsMouse
  readonly property real pointer: Tui.clamp(area.mouseX / Math.max(1, width), 0, 1)
  readonly property int fill: Tui.filled(dragging ? pointer : value, cols)

  signal picked(real fraction)

  implicitWidth: Math.ceil(cols * tui.cw)
  implicitHeight: tui.ch

  TuiText { tui: gauge.tui; text: Tui.repeat(gauge.full, gauge.fill); color: gauge.fillColor }
  TuiText { tui: gauge.tui; x: gauge.fill * gauge.tui.cw; text: Tui.repeat(gauge.empty, gauge.cols - gauge.fill); color: gauge.emptyColor }

  MouseArea {
    id: area
    anchors.fill: parent
    enabled: gauge.interactive
    hoverEnabled: true
    preventStealing: true
    cursorShape: Qt.PointingHandCursor
    onPositionChanged: if (pressed && gauge.live) gauge.picked(gauge.pointer)
    onReleased: gauge.picked(gauge.pointer)
  }
}
