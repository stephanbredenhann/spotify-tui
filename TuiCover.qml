// The album cover as terminal pixels. By default it's dithered in the theme's
// own palette (background, muted, accent, foreground), so any cover belongs
// on any theme; "album" keeps its colors.
import QtQuick
import "Tui.js" as Tui

Item {
  id: cover
  required property var tui
  property string file: ""            // local path
  property bool themed: true
  property int pixel: 3               // size of one pixel
  property int cells: 40              // pixels per side
  readonly property bool ready: file === "" || painted || failed
  property bool painted: false
  property bool failed: false

  implicitWidth: cells * pixel
  implicitHeight: cells * pixel

  // Dark to light, so a light theme doesn't turn the cover into a negative.
  readonly property var ramp: {
    var list = [tui.bg, tui.muted, tui.accent, tui.fg]
    return list.slice().sort(function(a, b) { return Tui.luminance(a.r, a.g, a.b) - Tui.luminance(b.r, b.g, b.b) })
  }
  readonly property string url: file !== "" ? "file://" + file.split("/").map(encodeURIComponent).join("/") : ""

  property var pixels: []             // averaged cover, kept for theme switches

  onUrlChanged: load()
  onRampChanged: canvas.requestPaint()
  onThemedChanged: canvas.requestPaint()
  onCellsChanged: load()
  Component.onCompleted: load()

  property string loaded: ""
  function load() {
    if (loaded === url && url !== "") return   // already on its way
    if (loaded !== "") canvas.unloadImage(loaded)
    loaded = url
    pixels = []
    painted = false
    failed = false
    if (url !== "" && !canvas.isImageLoaded(url)) canvas.loadImage(url)
    canvas.requestPaint()
  }

  Canvas {
    id: canvas
    anchors.fill: parent
    visible: cover.painted
    renderTarget: Canvas.Image
    onImageLoaded: {
      if (cover.url !== "" && isImageError(cover.url)) cover.failed = true
      requestPaint()
    }
    onAvailableChanged: if (available) requestPaint()
    onPaint: {
      var ctx = getContext("2d"), n = cover.cells, p = cover.pixel
      if (cover.pixels.length !== n * n) {
        if (cover.url === "" || !isImageLoaded(cover.url)) return
        ctx.clearRect(0, 0, width, height)
        ctx.drawImage(cover.url, 0, 0, width, height)
        var img = ctx.getImageData(0, 0, width, height)
        cover.pixels = Tui.average(img.data, img.width, img.height, n)
        unloadImage(cover.url)   // the pixels are all we need from here on
        cover.loaded = ""
      }
      ctx.clearRect(0, 0, width, height)
      var steps = cover.themed ? Tui.dither(cover.pixels, n, cover.ramp.length) : null
      for (var i = 0; i < n * n; i++) {
        var c = cover.pixels[i]
        ctx.fillStyle = steps ? cover.ramp[steps[i]] : Qt.rgba(c[0] / 255, c[1] / 255, c[2] / 255, 1)
        ctx.fillRect((i % n) * p, Math.floor(i / n) * p, p, p)
      }
      cover.painted = true
    }
  }

  // No cover (yet): an empty frame with a note in it.
  Rectangle {
    anchors.fill: parent
    visible: !cover.painted
    color: "transparent"
    border.width: cover.tui.lineWidth
    border.color: cover.tui.line
    TuiText { tui: cover.tui; anchors.centerIn: parent; text: "󰝚"; color: cover.tui.dim }
  }
}
