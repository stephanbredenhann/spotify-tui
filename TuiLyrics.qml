// Lyrics on the grid. Synced: the view follows the song and the current line
// fills character by character; click a line to jump there. Not synced: a page
// to scroll.
import QtQuick
import qs.Commons
import qs.Ui
import "Model.js" as Model
import "Tui.js" as Tui

Item {
  id: lyr
  required property var tui
  property int rows: 7
  property var lines: []
  property bool synced: true
  property int index: -1
  property real position: 0
  property bool karaoke: true
  property string message: ""         // shown when there are no lines

  signal seek(real seconds)

  readonly property int cols: Math.max(4, Math.floor(width / tui.cw) - 2)

  implicitHeight: rows * tui.ch

  function scroll(delta) {
    if (synced) return
    view.contentY = Tui.clamp(view.contentY + delta * tui.ch, view.originY,
      view.originY + Math.max(0, view.contentHeight - view.height))
  }

  TuiText { tui: lyr.tui; visible: lyr.lines.length === 0; text: lyr.message; color: lyr.tui.dim }

  ListView {
    id: view
    anchors.fill: parent
    clip: true
    model: lyr.lines
    cacheBuffer: lyr.tui.ch * 2
    boundsBehavior: Flickable.StopAtBounds
    interactive: !lyr.synced
    currentIndex: lyr.synced ? Math.max(0, lyr.index) : -1
    preferredHighlightBegin: lyr.tui.ch * 2
    preferredHighlightEnd: lyr.tui.ch * 3
    highlightRangeMode: lyr.synced ? ListView.StrictlyEnforceRange : ListView.NoHighlightRange
    highlightMoveDuration: Style.duration(180)
    highlightMoveVelocity: -1

    WheelScroll { flickable: view; enabled: !lyr.synced; stepHeight: lyr.tui.ch }

    delegate: Item {
      id: line
      required property var modelData
      required property int index
      readonly property bool current: lyr.synced && index === lyr.index
      readonly property var wrapped: Tui.wrap(modelData.text, lyr.cols)
      readonly property real gap: (index + 1 < lyr.lines.length ? lyr.lines[index + 1].t : modelData.t + 6) - modelData.t
      readonly property real sung: !current ? 0 : !lyr.karaoke ? 1
        : Model.clamp((lyr.position - modelData.t) / Model.sweepSpan(modelData.text, gap), 0, 1)
      readonly property var parts: Tui.sing(wrapped, sung)
      readonly property color rest: current ? lyr.tui.fg
        : (hover.containsMouse && hover.enabled) || !lyr.synced ? lyr.tui.fg : lyr.tui.dim

      width: view.width
      height: wrapped.length * lyr.tui.ch

      TuiText { tui: lyr.tui; visible: line.current; text: "▸"; color: lyr.tui.accent }
      Column {
        x: lyr.tui.cw * 2
        Repeater {
          model: line.wrapped.length
          Row {
            id: textRow
            required property int index
            readonly property var part: line.parts[index] || ({ sung: "", rest: "" })
            TuiText { tui: lyr.tui; text: textRow.part.sung; color: lyr.tui.accent; font.bold: line.current }
            TuiText { tui: lyr.tui; text: textRow.part.rest; color: line.rest; font.bold: line.current }
          }
        }
      }
      MouseArea {
        id: hover
        anchors.fill: parent
        enabled: lyr.synced && line.modelData.text !== ""
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: lyr.seek(line.modelData.t)
      }
    }
  }
}
