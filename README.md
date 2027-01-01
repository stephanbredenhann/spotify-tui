# Spotify TUI

A terminal-style Spotify player for the [Omarchy](https://omarchy.org) bar, drawn entirely in your theme's colors.

![Spotify TUI in Tokyo Night, Gruvbox and Catppuccin Latte](preview.png)

A fork of [Spotify Pulse](https://github.com/iammhador/omarchy-spotify-pulse) by iammhador, with the interface rewritten and the like button fixed so it shows whether a song is really in Liked Songs.

- **Follows your theme.** Colors, font, corner rounding and spacing come from Omarchy and change live with it. Even the cover is dithered in your theme's palette.
- **Keyboard first.** Every control shows its key, and every key hint can be clicked.
- Synced lyrics, recently played, sleep timer, share image, and no account, API key or Premium needed.

## Install

Needs Omarchy 4, the Spotify desktop app, `python3` and `curl`. Optional: `cava`, from the Arch repositories, for a real audio spectrum; without it the bars are only an animation.

```bash
omarchy plugin disable io.github.iammhador.spotify-pulse   # if you have Spotify Pulse
omarchy plugin add https://github.com/stephanbredenhann/spotify-tui.git --enable
```

Album covers are off until you allow downloads from Spotify's image servers:

```bash
omarchy bar set stephan.spotify-tui remoteCovers true
```

Update with `omarchy plugin update stephan.spotify-tui`.

Run one of the two at a time: they share play history (`~/.local/state/spotify-pulse`) and your own lyrics (`~/.local/share/spotify-pulse/lyrics`), so you can switch back without losing anything.

## Remove

```bash
omarchy plugin remove stephan.spotify-tui
rm -rf ~/.cache/spotify-tui
```

Play history and your own lyrics stay in the two `spotify-pulse` folders above. Delete those too if you don't use Spotify Pulse.

## Keys

In the bar: click opens the card, middle click plays or pauses, right click skips, scroll changes the volume.

| Key | Does |
| --- | --- |
| `space` `n` `p` | Play/pause, next, previous |
| `←` `→` `0`–`9` | Seek 5 s, jump to 0–90 % |
| `↑` `↓` `m` | Volume, mute |
| `h` | Like or unlike |
| `s` `r` | Shuffle, repeat |
| `j` `k` `enter` | Move through recently played, play the row (`j` `k` scroll unsynced lyrics) |
| `l` `[` `]` | Lyrics, and shift their timing |
| `z` | Sleep timer: 15, 30, 60 min, end of track, off |
| `c` | Copy a "now playing" image, also saved in Pictures/Spotify TUI |
| `o` `q` | Open Spotify, close |

The same actions work from scripts: `omarchy-shell spotify-tui playPause`, `next`, `like`, `lyrics`, `status` and so on.

## Settings

Set with `omarchy bar set stephan.spotify-tui <key> <value>`.

| Key | Default | |
| --- | --- | --- |
| `remoteCovers` | `false` | Download album covers from Spotify's image servers |
| `coverColors` | `theme` | `album` keeps the cover's own colors, pixelated |
| `maxWidth` `showArtist` `marquee` | `260` `true` `true` | The bar's text. Long titles scroll twice per song, and again when you hover |
| `pillProgress` | `true` | Progress line in the bar |
| `barLyrics` | `false` | Show the line being sung in the bar |
| `scrollAction` | `volume` | `volume`, `track` or `none` |
| `showWhenClosed` | `false` | Keep the widget when Spotify is closed |
| `karaoke` `visualizer` `history` `sleepFade` | `true` | Turn each off |

## Resource use

It's built to idle. Titles scroll a character at a time instead of redrawing on every screen refresh, the card and the hover preview are only built once you open them, `cava` only runs while the card is open, and the bar's progress line updates every few seconds.

## Privacy

Lyrics are looked up on [lrclib.net](https://lrclib.net) (title, artist, album, length), only while lyrics are shown. Covers are only downloaded if you turn on `remoteCovers`, from Spotify's image servers (`scdn.co`, `spotifycdn.com`), and cached in `~/.cache/spotify-tui` for a week. Both go over HTTPS without following redirects, with a size limit (2 MB for a cover, 512 KB for lyrics), and a cover must be a JPEG or PNG of at most 2048 pixels a side before it's shown, cached ones included. The cache and play history folders are readable only by you. The liked state is read from Spotify's local cache, read-only. Everything else stays on your machine.

## Tests

```bash
node tests/tui.test.js && node tests/model.test.js && python3 tests/liked.test.py && python3 tests/fetch.test.py
```

## License

MIT, see [LICENSE](LICENSE). Original work by iammhador.
