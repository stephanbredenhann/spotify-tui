// Recently played as a list with a cursor: j/k or the pointer moves it,
// Enter or a click plays the row.
import QtQuick
import qs.Ui
import "Tui.js" as Tui

Item {
  id: recent
  required property var tui
  property var items: []
  property int rows: 7
  property int cursor: 0
  property string emptyText: ""

  signal play(string uri)

  implicitHeight: rows * tui.ch
  onItemsChanged: cursor = Tui.clamp(cursor, 0, Math.max(0, items.length - 1))

  function move(delta) {
    cursor = Math.max(0, Tui.moveCursor(cursor, delta, items.length))
    list.positionViewAtIndex(cursor, ListView.Contain)
  }
  function playCursor() { if (items[cursor]) play(String(items[cursor].uri)) }
  function reset() { cursor = 0; list.positionViewAtBeginning() }

  TuiText { tui: recent.tui; visible: recent.items.length === 0; text: recent.emptyText; color: recent.tui.dim }

  ListView {
    id: list
    anchors.fill: parent
    clip: true
    model: recent.items
    cacheBuffer: 0
    boundsBehavior: Flickable.StopAtBounds

    // Rows scrolling under a still pointer must not steal the cursor.
    PointerMoveGate { id: moved; referenceItem: list }
    WheelScroll { flickable: list; gate: moved; stepHeight: recent.tui.ch }

    delegate: Rectangle {
      id: row
      required property var modelData
      required property int index
      readonly property bool current: index === recent.cursor
      readonly property string artist: String(modelData.artist || "")
      width: list.width
      height: recent.tui.ch
      color: current ? recent.tui.accent : "transparent"

      TuiText {
        id: name
        tui: recent.tui
        width: Math.min(implicitWidth, Math.floor(parent.width * (row.artist !== "" ? 0.62 : 1)))
        leftPadding: recent.tui.cw * 0.5
        elide: Text.ElideRight
        text: String(row.modelData.title || "")
        color: row.current ? recent.tui.bg : recent.tui.fg
        font.bold: row.current
      }
      TuiText {
        tui: recent.tui
        anchors.right: parent.right
        rightPadding: recent.tui.cw * 0.5
        width: Math.min(implicitWidth, parent.width - name.width - recent.tui.cw * 2)
        elide: Text.ElideRight
        text: row.artist
        color: row.current ? recent.tui.bg : recent.tui.dim
      }
      MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPositionChanged: function(m) { if (moved.moved(area, m)) recent.cursor = row.index }
        onClicked: { recent.cursor = row.index; recent.playCursor() }
      }
    }
  }
}
