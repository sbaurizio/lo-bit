<p align="center">
  <img src="docs/readme/banner.png" alt="Lo-Bit: pixel-art music player for Navidrome" width="100%">
</p>

<p align="center">
  <a href="https://sbaurizio.github.io/lo-bit/"><b>Website</b></a> ·
  <a href="https://github.com/sbaurizio/lo-bit/releases/latest"><b>Download</b></a> ·
  <a href="https://sbaurizio.github.io/lo-bit/install.html"><b>Install guide</b></a>
</p>

**A pixel-art music client for Navidrome and other Subsonic / OpenSubsonic servers, for iPhone and iPad.**

Lo-Bit streams *your* self-hosted library with an interface drawn entirely in pixel art: bitmap fonts,
grid-aligned icons, pixelated cover art and themes you can swap or import yourself.

Lo-Bit is based on [**Cassette**](https://github.com/CassetteLab/cassette) by Mathieu Dubart, a native
Swift / SwiftUI Subsonic client released under the MPL-2.0. Lo-Bit keeps Cassette's engine and adds its
own identity on top.

> **Status: 0.2.** Lo-Bit is made for iPhone; iPad is only lightly supported.
> Expect rough edges and report them in the issues.

<p align="center">
  <img src="docs/readme/screens.png" alt="Lo-Bit screens: player, home, album and downloaded songs, in three built-in themes" width="100%">
</p>

---

## Disclaimer

Lo-Bit is an independent, non-commercial open-source project.

- It is **not affiliated with, endorsed by, or sponsored by the Navidrome project** or its developers.
  "Navidrome" is used only to describe server compatibility.
- It is **not affiliated with, endorsed by, or sponsored by CassetteLab, Cassette, or Mathieu Dubart.**
  It is a separate project built from Cassette's open-source code, as the MPL-2.0 allows.
  Please do not report Lo-Bit issues to the Cassette project.

---

## Features

Lo-Bit:

- A pixel-art interface on every iPhone screen: bitmap font (with a "readable font" option), pixel icons,
  pixelated covers (theme colours, pixel with original colours, or original), scanlines
- Animated pilots (Anna, Susie) next to the player — they blink, sing and glow with the music — and a
  cover-first player layout
- Built-in themes (Holographic Night, Hero Pop, Ember Dusk, Sunset Shore) and importable `.lobittheme` packs, which can
  also bring their own pilot ([guide](theme-packs/README.md))
- Downloads with a choice of format (original, MP3, Opus) and an option to convert only FLAC files;
  offline mode with downloaded songs, lyrics and covers
- Search and filters in playlists and songs, Play / Shuffle, tap the artist or album in the player
- English, Italian, German, French, Spanish, Greek, Japanese, Chinese (Simplified and Traditional)

Inherited from Cassette:

- Background playback with lock screen and Control Center controls, AirPlay
- FLAC, MP3, AAC, WAV, Ogg/Vorbis and Opus playback
- Playlists, artists, albums, favorites (synced with the server), lyrics, queue management
- ListenBrainz scrobbling and recommendations, home-screen widget
- Custom HTTP headers for servers behind a reverse proxy; credentials stored only in the Keychain;
  no accounts, no tracking, no analytics

---

## Requirements

- iPhone with iOS 18 or later. **iPad (iPadOS 18+) is only lightly supported:** Lo-Bit runs there,
  but it is designed and tested for iPhone, and the iPad layout may have rough edges.
- A running Navidrome, Subsonic or OpenSubsonic server

## Installing

Lo-Bit is not on the App Store. It is distributed as an **unsigned `.ipa`** that you install with your
own Apple ID (sideloading).

**From your iPhone, with AltStore or SideStore (updates included).** Add this source in the app's
Sources tab, then install Lo-Bit from it:

```
https://raw.githubusercontent.com/sbaurizio/lo-bit/main/altstore-source.json
```

**From a computer, with [Sideloadly](https://sideloadly.io).** Download `Lo-Bit-<version>.ipa` from the
[latest release](https://github.com/sbaurizio/lo-bit/releases/latest) and install it with your Apple ID.

Development builds of every push to `main` are on the
[Actions tab](https://github.com/sbaurizio/lo-bit/actions/workflows/build-ipa.yml) (sign in to GitHub,
open the latest green run of **Build unsigned IPA**, download the `Lo-Bit-…` artifact and unzip it).

With a free Apple ID the app must be refreshed every 7 days, you can have at most 3 sideloaded apps
(AltStore / SideStore count as one), and the widget extension uses one extra App ID. CarPlay needs an
entitlement that sideloaded builds do not get.

## Building

There is no need for a Mac: the project is built exclusively by
[`.github/workflows/build-ipa.yml`](.github/workflows/build-ipa.yml) on GitHub's `xcode-27` runner
(Xcode 27, Swift 6). `.github/workflows/ci.yml` runs the test suite on demand.
See [CONTRIBUTING.md](CONTRIBUTING.md) for the architecture rules and quality gates.

---

## License

Lo-Bit is licensed under the [Mozilla Public License 2.0](LICENSE), like Cassette.

- Files that come from Cassette keep their original copyright and license header.
- New files are MPL-2.0 as well.
- See [NOTICE](NOTICE) and [COPYRIGHT](COPYRIGHT) for the original project's notices.

Cassette's code prior to its commit `21f9227` was licensed under GPL-3.0-or-later; that history is
preserved in this repository.

Dependencies: [SwiftSonic](https://github.com/MathieuDubart/swiftsonic) (MIT),
[AudioStreaming](https://github.com/dimitris-c/AudioStreaming) by Dimitris C. (MIT) and
[SwiftMuse](https://github.com/cassettelab/SwiftMuse) (MIT), all compatible with the MPL-2.0.

## Acknowledgments

- Lo-Bit is developed by [sbaurizio](https://github.com/sbaurizio) with the help of AI coding assistants:
  [Claude](https://www.anthropic.com/claude) by Anthropic, which planned, reviewed and wrote much of the code,
  and DeepSeek models run through [OpenCode](https://opencode.ai). Every change is reviewed before it lands.
- [Mathieu Dubart](https://github.com/MathieuDubart) and the [Cassette](https://github.com/CassetteLab/cassette)
  contributors, for the client this project is built on
- The [Navidrome](https://www.navidrome.org) team and the [OpenSubsonic](https://opensubsonic.netlify.app)
  community
