// A frame with its title set into the top line, like lazygit or btop:
//   ┌─ title ─────────── note ─┐
// The line is cut out around the labels rather than painted over, so it works
// on see-through popups, and corners follow the theme's rounding.
import QtQuick
import qs.Commons

Item {
  id: box
  required property var tui
  property string title: ""
  property string note: ""
  property color noteColor: tui.dim
  property bool active: false
  default property alias content: inner.data
  readonly property real innerWidth: inner.width

  implicitHeight: inner.childrenRect.height + tui.ch + Math.round(tui.ch * 0.5)

  readonly property int frameY: Math.round(tui.ch / 2)
  readonly property int titleEnd: title !== "" ? Math.ceil(titleText.x + titleText.width + tui.cw) : 0
  readonly property int noteStart: note !== "" ? Math.floor(noteText.x - tui.cw) : width

  component Slice: Item {
    clip: true
    Rectangle {
      x: -parent.x
      y: box.frameY - parent.y
      width: box.width
      height: box.height - box.frameY
      radius: Style.cornerRadius
      color: "transparent"
      border.width: box.tui.lineWidth
      border.color: box.active ? box.tui.accent : box.tui.line
    }
  }

  Slice { x: 0; y: box.frameY; height: box.tui.lineWidth; width: box.title !== "" ? Math.floor(titleText.x - box.tui.cw) : box.noteStart }
  Slice { x: box.titleEnd; y: box.frameY; height: box.tui.lineWidth; width: Math.max(0, box.noteStart - x); visible: box.title !== "" }
  Slice { x: Math.ceil(noteText.x + noteText.width + box.tui.cw); y: box.frameY; height: box.tui.lineWidth; width: Math.max(0, box.width - x); visible: box.note !== "" }
  Slice { x: 0; y: box.frameY + box.tui.lineWidth; width: box.width; height: box.height - y }

  TuiText {
    id: titleText
    tui: box.tui
    x: Math.round(box.tui.cw * 2.5)
    text: box.title
    color: box.active ? box.tui.accent : box.tui.fg
    font.bold: true
  }
  TuiText {
    id: noteText
    tui: box.tui
    x: Math.round(box.width - width - box.tui.cw * 2.5)
    width: Math.min(implicitWidth, box.width - box.titleEnd - box.tui.cw * 5)
    elide: Text.ElideRight
    text: box.note
    color: box.noteColor
  }

  Item {
    id: inner
    x: Math.round(box.tui.cw * 1.5)
    y: box.tui.ch
    width: box.width - 2 * x
    height: box.height - y - Math.round(box.tui.ch * 0.5)
  }
}
