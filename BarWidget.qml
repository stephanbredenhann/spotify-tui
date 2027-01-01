// Spotify TUI: a terminal-style Spotify player for the Omarchy bar.
//
// Bar:  play state, "Song — Artist" (or the line being sung) and a small
//       progress line. Left click opens the card, middle click plays/pauses,
//       right click skips, scroll changes Spotify's volume.
// Card: TuiCard.qml, three frames on a character grid, driven by the keyboard.
//
// Every color comes from the Omarchy theme through TuiTheme.qml.
//
// A fork of Spotify Pulse by iammhador (MIT). Shared state and every side
// effect live in Service.qml, created once by the shell, which is kept close
// to upstream. This file is the per-monitor UI on top of it.

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

BarWidget {
  id: root
  moduleName: "stephan.spotify-tui"

  // ---------------------------------------------------------------- service

  property var svc: null
  property int resolveTries: 0

  function resolveService() {
    if (svc) return
    if (bar && bar.shell && typeof bar.shell.serviceFor === "function")
      svc = bar.shell.serviceFor(moduleName) || null
  }

  // The service can finish loading after the widget; look again until it's up.
  Timer {
    interval: 250
    repeat: true
    running: root.svc === null && !localService.active
    onTriggered: {
      root.resolveService()
      // Still nothing after 5 s: the shell couldn't start it, so host one here
      // (per monitor, but better than an empty bar).
      if (!root.svc && ++root.resolveTries >= 20) localService.active = true
    }
  }
  Loader {
    id: localService
    active: false
    source: "Service.qml"
    onLoaded: if (!root.svc) root.svc = item
  }

  onBarChanged: resolveService()
  onSvcChanged: pushConfig()
  Component.onCompleted: resolveService()
  Component.onDestruction: {
    if (!svc) return
    if (viewing) svc.cardOpened(false)
    if (wantsLevels) svc.levelsWanted(false)
  }

  // ---------------------------------------------------------------- player

  readonly property var player: svc ? svc.player : null
  readonly property bool running: svc ? svc.running : false
  readonly property bool playing: svc ? svc.playing : false
  readonly property string title: svc ? svc.title : ""
  readonly property string artist: svc ? svc.artist : ""
  readonly property string album: svc ? svc.album : ""
  readonly property string artUrl: svc ? svc.artUrl : ""
  readonly property string trackKey: svc ? svc.trackKey : ""
  readonly property real duration: svc ? svc.duration : 0
  readonly property real position: svc ? svc.position : 0
  readonly property real progress: svc ? svc.progress : 0
  readonly property real volume: svc ? svc.volume : 0
  readonly property bool lyricsOn: svc ? svc.lyricsOn : false

  // ---------------------------------------------------------------- settings

  // `omarchy bar set` stores plain strings, so accept "false" / "0" too.
  function flag(name, fallback) {
    var v = setting(name, fallback)
    if (typeof v === "string") return !/^(false|0|no|off)$/i.test(v.trim())
    return !!v
  }
  function choice(name, fallback, options) {
    var v = String(setting(name, fallback)).trim().toLowerCase()
    return options.indexOf(v) !== -1 ? v : fallback
  }

  readonly property int maxWidth: Number(setting("maxWidth", 260)) > 0 ? Number(setting("maxWidth", 260)) : 260
  readonly property bool showArtist: flag("showArtist", true)
  readonly property bool marquee: flag("marquee", true)
  readonly property bool showWhenClosed: flag("showWhenClosed", false)
  // "theme": the cover dithered in the theme's palette. "album": its own colors.
  readonly property bool coverThemed: choice("coverColors", "theme", ["theme", "album"]) === "theme"
  readonly property bool remoteCovers: flag("remoteCovers", false)
  readonly property string scrollAction: choice("scrollAction", "volume", ["volume", "track", "none"])
  readonly property bool barLyrics: flag("barLyrics", false)
  readonly property bool visualizer: flag("visualizer", true)
  readonly property bool historyOn: flag("history", true)
  readonly property bool karaoke: flag("karaoke", true)
  readonly property bool pillProgress: flag("pillProgress", true)
  readonly property bool sleepFade: flag("sleepFade", true)

  readonly property var serviceConfig: ({
    albumColors: false, visualizer: visualizer, history: historyOn,
    barLyrics: barLyrics, pillProgress: pillProgress, sleepFade: sleepFade,
    remoteCovers: remoteCovers
  })
  onServiceConfigChanged: pushConfig()
  function pushConfig() { if (svc) svc.configure(serviceConfig) }

  // ---------------------------------------------------------------- look

  readonly property color barFg: bar ? bar.barForeground : Commons.Color.foreground
  readonly property bool motion: !Style.reduceMotion

  TuiTheme { id: theme; font: root.bar ? root.bar.fontFamily : Style.font.family }
  Commons.Translations { id: tr; directory: Qt.resolvedUrl("i18n") }

  // Audio levels from the visualizer (empty without cava).
  readonly property var levels: svc ? svc.levels : []
  readonly property bool vizLive: !!svc && svc.vizLive && levels.length > 0

  // ---------------------------------------------------------------- actions

  property bool popupOpen: false
  readonly property bool opened: popupOpen
  // The bar underlines a widget while its panel is open. This one's
  // label already shows that, so ask for a zero-length mark (the bar rounds it).
  readonly property real openPanelIndicatorWidth: 0.01
  readonly property real openPanelIndicatorHeight: 0.01
  property real volumeFlash: 0

  function open() { if (running) popupOpen = true }
  function close() { popupOpen = false }
  function toggle() { if (running) popupOpen = !popupOpen; else launch() }
  onRunningChanged: if (!running) close()

  function launch() { if (svc) svc.launch(); else Quickshell.execDetached(["spotify"]) }
  function playPause() { if (svc) svc.playPause() }
  function next() { if (svc) svc.next() }
  function previous() { if (svc) svc.previous() }
  function seekTo(seconds) { if (svc) svc.seekTo(seconds) }
  function setVolume(v) {
    if (!running || !player || !player.volumeSupported) return
    svc.setVolume(v)
    volumeFlash = 1
    volumeFlashTimer.restart()
  }
  function nudgeVolume(delta) { if (running) setVolume(volume + delta) }
  property real unmuted: 0.5
  function toggleMute() {
    if (volume > 0.001) { unmuted = volume; setVolume(0) }
    else setVolume(unmuted)
  }
  function toggleShuffle() { if (svc) svc.toggleShuffle() }
  function cycleRepeat() { if (svc) svc.cycleRepeat() }
  function toggleLyrics() { if (svc) svc.lyricsOn = !svc.lyricsOn }
  function toggleLike() { if (svc) svc.toggleLike() }
  function openInSpotify() { if (svc) svc.openInSpotify(); else launch() }

  // ---- share card
  // Render TuiShareCard off screen (it lives clipped away inside the bar,
  // so this works with the card closed too), save it as a PNG, then copy it
  // to the clipboard and keep a copy in ~/Pictures/Spotify TUI.
  property bool sharing: false
  property int shareWaits: 0
  readonly property string sharePath: (Quickshell.env("XDG_RUNTIME_DIR") || Quickshell.env("HOME") + "/.cache") + "/spotify-tui-share.png"

  function shareCard() {
    if (!running || sharing || title === "") return
    shareWaits = 0
    sharing = true
    shareWait.restart()
  }

  function shareFileName() {
    var name = (title + (artist ? " - " + artist : "")).replace(/[\/\\:*?"<>|\u0000-\u001f]/g, "").trim()
    return (name.substring(0, 80) || "Now playing") + ".png"
  }

  Timer {
    id: shareWait
    interval: 100
    repeat: true
    onTriggered: {
      var card = shareLoader.item
      // Give the cover up to 5 s to load; share without it after that.
      if (!card || (!card.ready && ++root.shareWaits < 50)) return
      stop()
      card.grabToImage(function(result) {
        if (result.saveToFile(root.sharePath)) {
          shareProc.fileName = root.shareFileName()
          shareProc.running = true
        } else {
          root.sharing = false
          root.toast(tr.t("share.failed"))
        }
      }, Qt.size(card.width * 2, card.height * 2))
    }
  }

  Process {
    id: shareProc
    property string fileName: ""
    command: ["sh", "-c",
      'dir=$(xdg-user-dir PICTURES 2>/dev/null); { [ -n "$dir" ] && [ "$dir" != "$HOME" ]; } || dir="$HOME/Pictures"\n'
      + 'dir="$dir/Spotify TUI"\n'
      + 'mkdir -p "$dir" && cp "$1" "$dir/$2" || exit 2\n'
      + 'wl-copy --type image/png < "$1" || exit 3',
      "sh", root.sharePath, fileName]
    onExited: function(code) {
      root.sharing = false
      var msg = tr.t(code === 0 ? "share.done" : code === 3 ? "share.notCopied" : "share.failed")
      if (root.popupOpen) root.toast(msg)
      else Quickshell.execDetached(["notify-send", "-a", "Spotify TUI", "Spotify TUI", msg])
    }
  }

  // Off screen: a zero-size clip keeps it from ever showing.
  Item {
    width: 0
    height: 0
    clip: true
    Loader {
      id: shareLoader
      active: root.sharing
      sourceComponent: TuiShareCard {
        tui: theme
        strings: tr
        file: root.svc ? root.svc.artFile : ""
        themed: root.coverThemed
        title: root.title
        artist: root.artist
        album: root.album
        position: root.position
        duration: root.duration
      }
    }
  }

  function toast(text) { if (popupOpen && panel.loadedContent) panel.loadedContent.toast(text) }

  // The heart follows the song's real Liked Songs state when Service can read
  // it (official Spotify desktop app). Otherwise fall back to the brief fill
  // that confirms the shortcut was sent.
  property bool likeFlash: false
  Timer {
    id: likeFlashTimer
    interval: 1300
    onTriggered: root.likeFlash = false
  }
  Connections {
    target: root.svc
    function onLikeSent(ok) {
      if (ok) {
        if (!root.svc || !root.svc.likeKnown) {
          root.likeFlash = true
          likeFlashTimer.restart()
        }
      } else {
        root.toast(tr.t("toast.likeFailed"))
      }
    }
  }

  Timer {
    id: volumeFlashTimer
    interval: 1100
    onTriggered: root.volumeFlash = 0
  }

  onPopupOpenChanged: {
    if (popupOpen) {
      hoverOpen = false
      if (panel.loadedContent) panel.loadedContent.reset()
      if (svc) svc.refreshLiked()
    }
  }

  // Hover preview: a small card with the cover, title and time, after a
  // short hover over the pill.
  property bool hoverOpen: false
  // Someone can see a moving playhead: the service updates it quickly.
  readonly property bool viewing: popupOpen || hoverOpen
  onViewingChanged: if (svc) svc.cardOpened(viewing)
  // Only the card shows the spectrum, so only it needs the audio analyzed.
  readonly property bool wantsLevels: popupOpen && visualizer
  onWantsLevelsChanged: if (svc) svc.levelsWanted(wantsLevels)

  Timer {
    id: hoverTimer
    interval: 450
    onTriggered: {
      // Not over another open panel: opening would close it.
      if (mouse.containsMouse && root.running && !root.popupOpen
          && root.bar && !root.bar.activePopout) root.hoverOpen = true
    }
  }
  QtObject {
    id: hoverOwner
    function close() { root.hoverOpen = false }
  }

  // Spotify blanks the metadata for a moment between tracks. Ride that out
  // instead of hiding the pill (and losing its text) for a frame.
  property bool bridging: false
  readonly property bool hasTitle: title !== ""
  onHasTitleChanged: {
    bridging = !hasTitle && running
    if (bridging) bridgeTimer.restart()
  }
  Timer {
    id: bridgeTimer
    interval: 1500
    onTriggered: root.bridging = false
  }

  // ---------------------------------------------------------------- ipc

  IpcHandler {
    target: "spotify-tui"
    function toggle(): void { root.toggle() }
    function close(): void { root.close() }
    function playPause(): void { root.playPause() }
    function next(): void { root.next() }
    function previous(): void { root.previous() }
    function lyrics(): void { root.toggleLyrics() }
    function shuffle(): void { root.toggleShuffle() }
    function repeat(): void { root.cycleRepeat() }
    function volume(percent: int): void { root.setVolume(percent / 100) }
    // Minutes until pause; 0 turns it off, -1 pauses when the track ends.
    function sleep(minutes: int): void { if (root.svc) root.svc.setSleep(minutes) }
    function clearHistory(): void { if (root.svc) root.svc.clearHistory() }
    // Add/remove the current song in Liked Songs (via Spotify's shortcut).
    function like(): void { root.toggleLike() }
    // Bring Spotify forward on the current song's page.
    function open(): void { root.openInSpotify() }
    // Copy a "Now playing" image to the clipboard (also saved to Pictures).
    function share(): void { root.shareCard() }
    function status(): string {
      var s = root.svc
      return JSON.stringify({
        running: root.running, playing: root.playing, popupOpen: root.popupOpen,
        title: root.title, artist: root.artist, album: root.album,
        uri: s ? s.trackUri : "",
        liked: s ? s.liked : false, likeKnown: s ? s.likeKnown : false,
        likeBusy: s ? s.likeBusy : false,
        position: Math.round(root.position * 10) / 10, duration: root.duration,
        shuffle: root.player ? root.player.shuffle : false,
        loop: root.player ? root.player.loopState : 0,
        volume: root.volume,
        lyricsOn: root.lyricsOn, lyricsStatus: s ? s.lyricsStatus : "",
        lyricsSynced: s ? s.lyricsSynced : true, lyricsLines: s ? s.lyricLines.length : 0,
        lyricsOffset: s ? s.lyricsOffset : 0,
        visualizer: s ? (s.vizLive ? "live" : (s.cavaFound ? "idle" : "no-cava")) : "",
        sleep: s ? s.sleepMinutes : 0, sleepLeft: s ? s.sleepLeft : 0,
        history: s ? s.history.length : 0,
        today: s ? { seconds: Math.round(s.listenedToday), songs: s.statsSongs } : null
      })
    }
  }

  // ================================================================ BAR

  readonly property bool shown: svc !== null && (running ? (title !== "" || bridging) : showWhenClosed)
  visible: shown && !vertical
  implicitWidth: shown && !vertical ? pill.width : 0
  implicitHeight: barSize

  readonly property string trackText: title + (showArtist && artist ? " — " + artist : "")
  readonly property string lyricText: svc ? svc.currentLine : ""
  readonly property bool showingLyric: running && barLyrics && playing && lyricText !== ""

  Item {
    id: pill
    anchors.verticalCenter: parent.verticalCenter
    height: root.barSize
    width: pillRow.width + Style.space(12)
    opacity: root.running ? 1 : 0.6

    // Spotify blanks the title between tracks: keep the old text meanwhile.
    property string label: ""
    readonly property string wanted: !root.running ? tr.t("bar.open") : (root.showingLyric ? root.lyricText : root.trackText)
    readonly property bool between: root.running && root.title === ""
    onWantedChanged: if (!between) label = wanted
    Component.onCompleted: if (!between) label = wanted

    Row {
      id: pillRow
      anchors.centerIn: parent
      spacing: theme.cw

      TuiText {
        tui: theme
        text: root.playing ? "▶" : "■"
        color: root.playing ? theme.accent : root.barFg
      }
      TuiMarquee {
        id: scroller
        tui: theme
        width: Math.min(implicitWidth, root.maxWidth)
        text: pill.label
        color: root.barFg
        font.italic: root.showingLyric
        active: root.marquee && root.playing && !root.popupOpen
      }
      // Progress, or Spotify's volume right after a scroll.
      TuiGauge {
        readonly property bool volumeMode: root.volumeFlash > 0
        visible: root.running && (volumeMode || (root.pillProgress && root.duration > 0))
        tui: theme
        cols: 8
        value: volumeMode ? root.volume : root.progress
        full: volumeMode ? "|" : "━"
        empty: volumeMode ? "·" : "─"
        fillColor: volumeMode ? root.barFg : theme.accent
        emptyColor: Util.alpha(root.barFg, 0.3)
      }
      TuiText {
        tui: theme
        visible: !!root.svc && root.svc.sleepActive
        text: "z"
        color: theme.warning
      }
    }

    MouseArea {
      id: mouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
      onClicked: function(m) {
        if (m.button === Qt.MiddleButton) root.playPause()
        else if (m.button === Qt.RightButton) root.next()
        else root.toggle()
      }
      onWheel: function(w) {
        if (!root.running || w.angleDelta.y === 0) return
        var up = w.angleDelta.y > 0
        if (root.scrollAction === "volume") root.nudgeVolume(up ? 0.05 : -0.05)
        else if (root.scrollAction === "track") { if (up) root.previous(); else root.next() }
      }
      onEntered: {
        scroller.restart()   // hovering reads a long title again
        if (root.running) hoverTimer.restart()
        else if (root.bar) root.bar.showTooltip(root, tr.t("bar.open"))
      }
      onExited: {
        hoverTimer.stop()
        root.hoverOpen = false
        if (root.bar) root.bar.hideTooltip(root)
      }
      onPressed: {
        hoverTimer.stop()
        root.hoverOpen = false
        if (root.bar) root.bar.hideTooltip(root)
      }
    }
  }

  // ================================================================ CARD

  KeyboardPanel {
    id: panel
    anchorItem: pill
    owner: root
    bar: root.bar
    open: root.popupOpen
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Math.ceil(theme.cw * 60) + panel.padding * 2)
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    // Built the first time the card opens.
    content: TuiCard {
      focus: true
      ctl: root
      tui: theme
      strings: tr
      live: root.popupOpen
    }
  }

  // ================================================================ HOVER PREVIEW

  PopupCard {
    id: preview
    anchorItem: pill
    owner: hoverOwner
    bar: root.bar
    triggerMode: "hover"
    open: root.hoverOpen && root.running
    contentWidth: preview.fittedContentWidth(Math.ceil(theme.cw * 40) + preview.padding * 2)
    contentHeight: preview.fittedContentHeight(theme.ch * 3)

    // Built on the first hover.
    Loader {
      width: parent.width
      active: root.hoverOpen || item !== null
      sourceComponent: previewContent
    }
  }

  Component {
    id: previewContent
    Column {
      id: previewColumn

      TuiText { tui: theme; width: parent.width; elide: Text.ElideRight; text: root.title; font.bold: true }
      TuiText {
        tui: theme
        width: parent.width
        elide: Text.ElideRight
        text: root.artist + (root.album && root.album !== root.title ? " · " + root.album : "")
        color: theme.dim
      }
      Row {
        spacing: theme.cw
        TuiText { id: previewAt; tui: theme; text: Model.timestamp(root.position); color: theme.dim }
        TuiGauge {
          tui: theme
          cols: Math.max(1, Math.floor((previewColumn.width - previewAt.width - previewEnd.width) / theme.cw) - 2)
          value: root.progress
        }
        TuiText { id: previewEnd; tui: theme; text: Model.timestamp(root.duration); color: theme.dim }
      }
    }
  }
}
