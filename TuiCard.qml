// The player: three frames on a character grid, and a line of key hints.
// It draws the state of `ctl` (the bar widget) and calls its functions.
import QtQuick
import Quickshell.Services.Mpris
import qs.Commons as Commons
import "Model.js" as Model
import "Tui.js" as Tui

FocusScope {
  id: card
  required property var ctl
  required property var tui
  required property var strings
  property bool live: false           // on screen

  readonly property var svc: ctl.svc
  readonly property var player: ctl.player
  readonly property int cols: Math.floor((width - 2 * Math.round(tui.cw * 1.5)) / tui.cw)
  readonly property bool lyricsOn: ctl.lyricsOn
  readonly property bool listShown: lyricsOn || ctl.historyOn
  readonly property bool liked: !!svc && (svc.liked || ctl.likeFlash)

  property string message: ""         // briefly replaces the key hints
  function toast(text) { message = text; messageTimer.restart() }
  function reset() { recent.reset() }
  Timer { id: messageTimer; interval: 2600; onTriggered: card.message = "" }

  implicitHeight: column.implicitHeight

  Keys.onPressed: function(e) {
    var mods = e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)
    if (mods) return
    if (e.key >= Qt.Key_0 && e.key <= Qt.Key_9) ctl.seekTo(ctl.duration * (e.key - Qt.Key_0) / 10)
    else switch (e.key) {
      case Qt.Key_Escape:
      case Qt.Key_Q: ctl.close(); break
      case Qt.Key_Space: ctl.playPause(); break
      case Qt.Key_Left: ctl.seekTo(ctl.position - 5); break
      case Qt.Key_Right: ctl.seekTo(ctl.position + 5); break
      case Qt.Key_Up: ctl.nudgeVolume(0.05); break
      case Qt.Key_Down: ctl.nudgeVolume(-0.05); break
      case Qt.Key_J: if (lyricsOn) lyrics.scroll(1); else recent.move(1); break
      case Qt.Key_K: if (lyricsOn) lyrics.scroll(-1); else recent.move(-1); break
      case Qt.Key_Return:
      case Qt.Key_Enter: if (!lyricsOn && ctl.historyOn) recent.playCursor(); break
      case Qt.Key_N: ctl.next(); break
      case Qt.Key_P: ctl.previous(); break
      case Qt.Key_S: ctl.toggleShuffle(); break
      case Qt.Key_R: ctl.cycleRepeat(); break
      case Qt.Key_L: ctl.toggleLyrics(); break
      case Qt.Key_H: ctl.toggleLike(); break
      case Qt.Key_M: ctl.toggleMute(); break
      case Qt.Key_O: ctl.openInSpotify(); ctl.close(); break
      case Qt.Key_C: ctl.shareCard(); break
      case Qt.Key_Z: if (svc) svc.cycleSleep(); break
      case Qt.Key_BracketLeft: if (svc && lyricsOn) svc.nudgeLyrics(0.5); break
      case Qt.Key_BracketRight: if (svc && lyricsOn) svc.nudgeLyrics(-0.5); break
      default: return
    }
    e.accepted = true
  }

  Column {
    id: column
    width: parent.width
    spacing: Math.round(card.tui.ch * 0.25)

    // ---- now playing ------------------------------------------------------
    TuiBox {
      id: now
      tui: card.tui
      width: parent.width
      active: card.ctl.playing
      title: card.strings.t("box.nowPlaying")
      note: card.liked ? card.strings.t("like.liked") : ""
      noteColor: card.tui.accent

      Column {
        width: parent.width
        topPadding: Math.round(card.tui.ch * 0.25)
        spacing: Math.round(card.tui.ch * 0.5)

        Row {
          width: parent.width
          spacing: Math.round(card.tui.cw * 2)

          TuiCover {
            id: cover
            tui: card.tui
            file: card.svc ? card.svc.artFile : ""
            themed: card.ctl.coverThemed
            pixel: Math.max(2, Math.round(card.tui.ch / 6))
            cells: Math.floor(card.tui.ch * 8 / pixel)
          }

          Item {
            id: side
            width: parent.width - cover.width - parent.spacing
            height: cover.height

            Column {
              width: parent.width
              PulseMarquee {
                width: parent.width
                height: card.tui.ch
                text: card.ctl.title || card.strings.t("state.nothing")
                color: card.tui.fg
                font.family: card.tui.font
                font.pixelSize: card.tui.size
                font.bold: true
                active: card.live
              }
              TuiText { tui: card.tui; width: parent.width; elide: Text.ElideRight; text: card.ctl.artist; color: card.tui.accent }
              TuiText {
                tui: card.tui
                width: parent.width
                elide: Text.ElideRight
                text: card.ctl.album !== card.ctl.title ? card.ctl.album : ""
                color: card.tui.dim
              }
            }
            Column {
              anchors.bottom: parent.bottom
              width: parent.width
              spacing: Math.round(card.tui.ch * 0.25)
              TuiSpectrum {
                tui: card.tui
                visible: card.ctl.visualizer
                cols: Math.max(1, Math.floor(side.width / card.tui.cw))
                rows: 2
                playing: card.ctl.playing
                levels: card.ctl.vizLive ? card.ctl.levels : []
                live: card.live
              }
              TuiText {
                tui: card.tui
                text: card.ctl.playing ? "▶ " + card.strings.t("state.playing") : "■ " + card.strings.t("state.paused")
                color: card.ctl.playing ? card.tui.accent : card.tui.dim
              }
            }
          }
        }

        Item {
          width: parent.width
          height: card.tui.ch
          opacity: card.ctl.duration > 0 ? 1 : 0.4

          TuiText {
            id: elapsed
            tui: card.tui
            // Hovering the line previews the time under the pointer.
            text: Model.timestamp(seek.hovering || seek.dragging ? seek.pointer * card.ctl.duration : card.ctl.position)
            color: seek.hovering || seek.dragging ? card.tui.accent : card.tui.dim
          }
          TuiGauge {
            id: seek
            readonly property real room: total.x - elapsed.width - card.tui.cw * 2
            tui: card.tui
            x: elapsed.width + card.tui.cw
            // A fixed cell for the elapsed time would jump at 10:00; this follows it.
            cols: Math.max(1, Math.floor(room / card.tui.cw))
            value: card.ctl.progress
            interactive: !!card.player && card.player.canSeek && card.ctl.duration > 0
            onPicked: function(f) { card.ctl.seekTo(f * card.ctl.duration) }
          }
          TuiText { id: total; tui: card.tui; anchors.right: parent.right; text: Model.timestamp(card.ctl.duration); color: card.tui.dim }
        }
      }
    }

    // ---- controls -----------------------------------------------------------
    TuiBox {
      tui: card.tui
      width: parent.width
      title: card.strings.t("box.controls")

      Column {
        width: parent.width

        Row {
          id: transport
          spacing: Math.round(card.tui.cw * 3)
          TuiKey {
            tui: card.tui; hint: "p"; label: card.strings.t("key.previous")
            enabled: !!card.player && (card.player.canGoPrevious || card.player.canSeek)
            onClicked: card.ctl.previous()
          }
          TuiKey {
            tui: card.tui; hint: card.strings.t("key.space")
            label: card.strings.t(card.ctl.playing ? "key.pause" : "key.play")
            enabled: card.ctl.running
            onClicked: card.ctl.playPause()
          }
          TuiKey {
            tui: card.tui; hint: "n"; label: card.strings.t("key.next")
            enabled: !!card.player && card.player.canGoNext
            onClicked: card.ctl.next()
          }
        }
        Row {
          spacing: Math.round(card.tui.cw * 3)
          TuiKey {
            tui: card.tui; hint: "s"
            on: !!card.player && card.player.shuffle
            label: card.strings.t(on ? "key.shuffleOn" : "key.shuffleOff")
            enabled: !!card.player && card.player.shuffleSupported
            onClicked: card.ctl.toggleShuffle()
          }
          TuiKey {
            readonly property int loop: card.player ? card.player.loopState : MprisLoopState.None
            tui: card.tui; hint: "r"
            on: loop !== MprisLoopState.None
            label: card.strings.t(loop === MprisLoopState.Track ? "key.repeatTrack" : on ? "key.repeatAll" : "key.repeatOff")
            enabled: !!card.player && card.player.loopSupported
            onClicked: card.ctl.cycleRepeat()
          }
          TuiKey {
            tui: card.tui; hint: "h"
            on: card.liked
            label: card.strings.t(!!card.svc && card.svc.liked ? "key.unlike" : "key.like")
            enabled: card.ctl.running && !(card.svc && card.svc.likeBusy)
            onClicked: card.ctl.toggleLike()
          }
        }
        Item {
          width: parent.width
          height: card.tui.ch
          visible: !!card.player && card.player.volumeSupported

          TuiKey {
            id: volKey
            tui: card.tui; hint: "m"
            on: card.ctl.volume <= 0.001
            label: card.strings.t(on ? "volume.muted" : "volume.label")
            onClicked: card.ctl.toggleMute()
          }
          TuiGauge {
            tui: card.tui
            x: volKey.width + card.tui.cw
            cols: Math.max(1, Math.floor((percent.x - x - card.tui.cw) / card.tui.cw))
            value: card.ctl.volume
            full: "|"
            empty: "·"
            fillColor: card.tui.fg
            interactive: true
            live: true
            onPicked: function(f) { card.ctl.setVolume(f) }
          }
          TuiText {
            id: percent
            tui: card.tui
            anchors.right: parent.right
            width: Math.ceil(card.tui.cw * 4)
            horizontalAlignment: Text.AlignRight
            text: Math.round(card.ctl.volume * 100) + "%"
            color: card.tui.dim
          }
        }
      }
    }

    // ---- recent / lyrics ----------------------------------------------------
    TuiBox {
      tui: card.tui
      width: parent.width
      visible: card.listShown
      title: card.strings.t(card.lyricsOn ? "box.lyrics" : "box.recent")
      note: {
        var s = card.svc
        if (!s) return ""
        if (card.lyricsOn) {
          if (s.lyricLines.length === 0) return ""
          if (!s.lyricsSynced) return card.strings.t("lyrics.plain")
          return s.lyricsOffset === 0 ? "" : card.strings.t("lyrics.offset").arg((s.lyricsOffset > 0 ? "+" : "") + s.lyricsOffset.toFixed(1))
        }
        if (s.listenedToday < 60 && s.statsSongs === 0) return ""
        return card.strings.tn("recent.today", s.statsSongs).arg(s.statsSongs).arg(Model.formatListening(s.listenedToday))
      }

      Item {
        width: parent.width
        height: 7 * card.tui.ch

        TuiRecent {
          id: recent
          anchors.fill: parent
          tui: card.tui
          visible: !card.lyricsOn
          emptyText: card.strings.t("recent.empty")
          items: {
            var s = card.svc
            return s && card.ctl.historyOn ? s.history.filter(function(e) { return e.uri !== s.trackUri }) : []
          }
          onPlay: function(uri) { if (card.svc) card.svc.playUri(uri) }
        }
        TuiLyrics {
          id: lyrics
          anchors.fill: parent
          tui: card.tui
          visible: card.lyricsOn
          lines: card.svc && card.lyricsOn ? card.svc.lyricLines : []
          synced: card.svc ? card.svc.lyricsSynced : true
          index: card.svc ? card.svc.lyricIdx : -1
          position: card.svc ? card.svc.lyricsPosition : 0
          karaoke: card.ctl.karaoke
          message: card.svc && card.svc.lyricsStatus !== "" ? card.strings.t("lyrics." + card.svc.lyricsStatus) : ""
          onSeek: function(t) { card.ctl.seekTo(t - (card.svc ? card.svc.lyricsOffset : 0)) }
        }
      }
    }

    // ---- key hints ------------------------------------------------------------
    Item {
      width: parent.width
      height: hints.implicitHeight

      TuiText {
        tui: card.tui
        visible: card.message !== ""
        x: Math.round(card.tui.cw)
        width: parent.width - 2 * x
        elide: Text.ElideRight
        text: "> " + card.message
        color: card.tui.warning
      }
      Flow {
        id: hints
        visible: card.message === ""
        x: Math.round(card.tui.cw)
        width: parent.width - x
        spacing: Math.round(card.tui.cw * 1.5)
        TuiKey {
          tui: card.tui; hint: "l"
          label: card.strings.t(card.lyricsOn ? "key.recent" : "key.lyrics")
          onClicked: card.ctl.toggleLyrics()
        }
        TuiKey {
          readonly property var s: card.svc
          tui: card.tui; hint: "z"
          on: !!s && s.sleepActive
          label: !on ? card.strings.t("key.sleepOff")
            : s.sleepEndOfTrack ? card.strings.t("key.sleepTrack") : card.strings.t("key.sleepMinutes").arg(s.sleepLeft)
          onClicked: if (s) s.cycleSleep()
        }
        TuiKey { tui: card.tui; hint: "c"; label: card.strings.t("key.share"); on: card.ctl.sharing; onClicked: card.ctl.shareCard() }
        TuiKey { tui: card.tui; hint: "o"; label: card.strings.t("key.open"); onClicked: { card.ctl.openInSpotify(); card.ctl.close() } }
        TuiKey { tui: card.tui; hint: "q"; label: card.strings.t("key.close"); onClicked: card.ctl.close() }
      }
    }
  }
}
