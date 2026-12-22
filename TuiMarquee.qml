// One line of text that scrolls when it doesn't fit, a character at a time
// like a terminal would. That's also what makes it cheap: a few redraws a
// second instead of one per screen refresh. After `passes` round trips it
// rests, cut off with an ellipsis, and costs nothing until `restart()` or new
// text.
import QtQuick
import qs.Commons

Item {
  id: m
  required property var tui
  property string text: ""
  property color color: tui.fg
  property alias font: label.font
  property bool active: true
  property int passes: 2

  readonly property real fullWidth: metrics.advanceWidth
  readonly property int steps: Math.max(0, Math.ceil((fullWidth - width) / tui.cw - 0.05))
  readonly property bool scrolling: active && steps > 0 && done < passes && !Style.reduceMotion

  property int step: 0
  property int dir: 1
  property int done: 0

  implicitWidth: Math.ceil(fullWidth)
  implicitHeight: tui.ch
  clip: steps > 0

  function restart() { step = 0; dir = 1; done = 0 }
  onTextChanged: restart()

  TextMetrics { id: metrics; font: label.font; text: m.text }

  TuiText {
    id: label
    tui: m.tui
    text: m.text
    color: m.color
    x: m.scrolling ? -m.step * m.tui.cw : 0   // whole characters, never a sliver of one
    width: m.scrolling ? implicitWidth : m.width
    elide: m.scrolling ? Text.ElideNone : Text.ElideRight
  }

  Timer {
    // Rest at both ends.
    interval: m.step === 0 || m.step >= m.steps ? 1600 : 220
    repeat: true
    running: m.scrolling
    onTriggered: {
      if (m.step >= m.steps) m.dir = -1
      else if (m.step <= 0) m.dir = 1
      m.step += m.dir
      if (m.step <= 0 && m.dir < 0) m.done++
    }
  }
}
