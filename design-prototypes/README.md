# Lo-Bit design prototypes

Static HTML/CSS pages used to agree on Lo-Bit's pixel-art design before it is built in SwiftUI.
Open any `index.html` directly in a browser (double-click it); no build step or server is needed.
Pixel fonts are loaded from Google Fonts, so an internet connection is needed for them; without it
the pages fall back to a monospace font.

All artwork in these pages (pilot, mecha, cover scenes, icons) is original and drawn from code.

| # | Page | Purpose | Status |
|---|------|---------|--------|
| 01 | [`01-player-styles/`](01-player-styles/index.html) | Player screen in three styles (4-color, 16-bit, hybrid), "holographic night" theme, pilot portrait that reacts to playback, cover pixelation test with your own image | Done: style C (hybrid) chosen |
| 02 | [`02-player-anna/`](02-player-anna/index.html) | Player in style C with Anna, Lo-Bit's original pilot (full 95x127 drawing on its native pixel grid, own 32-color palette: happy closed eyes, sing, pulsing headset, sparkles), sprite sheet | Approved |
| 03 | [`03-library/`](03-library/index.html) | Home with the library (pinned, library rows, recently added/downloaded) and the Albums screen (filter, sort chips, grid/list), mini player with Anna, tab bar; covers generated from code | Approved |
| 04 | [`04-album/`](04-album/index.html) | Album detail (hero cover, actions, two-disc tracklist with now-playing row, more menu) and the download sheet (Original / MP3 320 / MP3 192 / Opus 128, cellular toggle, storage, progress) | Approved |
| 05 | [`05-queue/`](05-queue/index.html) | Queue: now-playing card, shuffle / repeat (off, all, one) / endless (Smart Shuffle auto-extend), drag to reorder, swipe to remove with undo, track menu, clear; empty state with Anna | Approved |
| 06 | [`06-settings/`](06-settings/index.html) | Settings (new Appearance section: theme, readable font, reduce motion, pilot portrait; plus the existing playback, downloads, cache, server, integrations, about) and the Theme screen with installed theme packs applied live and pack import | Awaiting review |

Prototypes 02–05 are linked like the app: in the library (03) the mini player opens the player (02) and an album opens the album detail (04); in the player, Queue opens the queue (05); the gear on Home opens the settings (06); the back and close buttons go back.

Concept art used as drawing reference lives in `_refs/`, which is kept local and not published.
