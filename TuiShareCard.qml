// The "now playing" image for sharing: the same frame, on the theme's background.
import QtQuick
import "Model.js" as Model

Rectangle {
  id: share
  required property var tui
  required property var strings
  property string file: ""
  property bool themed: true
  property string title: ""
  property string artist: ""
  property string album: ""
  property real position: 0
  property real duration: 0
  readonly property bool ready: cover.ready

  width: Math.ceil(tui.cw * 48)
  height: box.height + tui.ch * 2
  color: tui.bg

  TuiBox {
    id: box
    tui: share.tui
    active: true
    x: share.tui.ch
    y: Math.round(share.tui.ch * 0.75)
    width: share.width - 2 * x
    height: implicitHeight
    title: share.strings.t("box.nowPlaying")
    note: "spotify"

    Column {
      width: parent.width
      topPadding: Math.round(share.tui.ch * 0.25)
      TuiCover {
        id: cover
        tui: share.tui
        file: share.file
        themed: share.themed
        pixel: 4
        cells: Math.floor(parent.width / pixel)
      }
      Item { width: 1; height: Math.round(share.tui.ch * 0.5) }
      TuiText { tui: share.tui; width: parent.width; elide: Text.ElideRight; text: share.title; font.bold: true }
      TuiText { tui: share.tui; width: parent.width; elide: Text.ElideRight; text: share.artist; color: share.tui.accent }
      TuiText { tui: share.tui; width: parent.width; elide: Text.ElideRight; text: share.album; color: share.tui.dim; visible: text !== "" && text !== share.title }
      Row {
        spacing: Math.round(share.tui.cw)
        TuiText { id: at; tui: share.tui; text: Model.timestamp(share.position); color: share.tui.dim }
        TuiGauge {
          tui: share.tui
          cols: Math.max(1, Math.floor((box.innerWidth - at.width - end.width) / share.tui.cw) - 2)
          value: share.duration > 0 ? share.position / share.duration : 0
        }
        TuiText { id: end; tui: share.tui; text: Model.timestamp(share.duration); color: share.tui.dim }
      }
    }
  }
}
