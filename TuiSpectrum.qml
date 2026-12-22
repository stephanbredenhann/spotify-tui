// Block-character style spectrum: one column per cell, in eighths of a cell.
// Real levels when cava runs, drifting waves otherwise, a flat line on pause.
import QtQuick
import qs.Commons
import "Tui.js" as Tui

Item {
  id: spec
  required property var tui
  property int cols: 24
  property int rows: 2
  property var levels: []
  property bool playing: false
  property bool live: false

  property real phase: 0
  readonly property int steps: rows * 8
  readonly property bool faking: playing && levels.length === 0
  readonly property var shown: !playing ? [] : (levels.length ? Tui.resample(levels, cols) : Tui.idleLevels(cols, phase))

  implicitWidth: Math.ceil(cols * tui.cw)
  implicitHeight: rows * tui.ch

  Timer {
    interval: 110
    repeat: true
    running: spec.live && spec.faking && !Style.reduceMotion
    onTriggered: spec.phase += 0.11
  }

  Repeater {
    model: spec.cols
    Rectangle {
      required property int index
      readonly property int step: Math.max(1, Math.round((spec.shown[index] || 0) * spec.steps))
      x: Math.round(index * spec.tui.cw)
      width: Math.max(1, Math.round((index + 1) * spec.tui.cw) - x - 1)
      height: Math.max(1, Math.round(step * spec.height / spec.steps))
      y: spec.height - height
      color: spec.playing ? spec.tui.accent : spec.tui.line
    }
  }
}
