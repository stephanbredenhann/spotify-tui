// "[n] next": a key hint you can also click. Hovering inverts it, the way a
// terminal shows a selection.
import QtQuick

Rectangle {
  id: key
  required property var tui
  property string hint: ""
  property string label: ""
  property bool on: false            // the thing it toggles is on
  readonly property bool hot: area.containsMouse && enabled

  signal clicked()

  implicitWidth: row.width
  implicitHeight: tui.ch
  opacity: enabled ? 1 : 0.4
  color: hot ? tui.accent : "transparent"

  Row {
    id: row
    TuiText { tui: key.tui; text: "["; color: key.hot ? key.tui.bg : key.tui.dim }
    TuiText { tui: key.tui; text: key.hint; color: key.hot ? key.tui.bg : key.tui.accent; font.bold: true }
    TuiText { tui: key.tui; text: "] "; color: key.hot ? key.tui.bg : key.tui.dim }
    TuiText { tui: key.tui; text: key.label; color: key.hot ? key.tui.bg : (key.on ? key.tui.accent : key.tui.fg) }
  }

  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: key.clicked()
  }
}
