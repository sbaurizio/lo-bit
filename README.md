# Lo-Bit

**A pixel-art music client for Navidrome and other Subsonic / OpenSubsonic servers, for iPhone and iPad.**

Lo-Bit streams *your* self-hosted library with an interface drawn entirely in pixel art: bitmap fonts,
grid-aligned icons, pixelated cover art and themes you can swap or import yourself.

Lo-Bit is based on [**Cassette**](https://github.com/CassetteLab/cassette) by Mathieu Dubart, a native
Swift / SwiftUI Subsonic client released under the MPL-2.0. Lo-Bit keeps Cassette's engine and adds its
own identity on top.

> **Status: 0.1 — first public build.** The whole iPhone interface is pixel art; the iPad still uses
> Cassette's original layout. Expect rough edges and report them in the issues.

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

Inherited from Cassette today:

- Background playback with lock screen and Control Center controls, AirPlay
- Offline mode: download albums, playlists or single tracks
- FLAC, MP3, AAC, WAV and Ogg/Vorbis playback through the AudioStreaming engine
- Playlists, artists, albums, favorites (synced with the server), search, lyrics, queue management
- Yearly listening recap (Lo-Bit Wrapped), ListenBrainz scrobbling and recommendations
- Home-screen widget
- Custom HTTP headers for servers behind a reverse proxy; credentials stored only in the Keychain;
  no accounts, no tracking, no analytics

## Roadmap

1. **Design** — HTML/CSS prototypes of library, album, player, queue and settings screens.
2. **Pixel skin** — a theme system (palette, images, bitmap fonts, user-importable theme packs) and
   reusable pixel-art SwiftUI components, kept separate from the app logic. A "readable font"
   option for accessibility.
3. **New features** — create / edit / delete playlists; downloads with a choice of codec and bitrate;
   smart shuffle (no same artist twice in a row, weighted by favorites and ratings, similar songs),
   stations from a song or an artist, and an endless queue.
4. **Extras** — pixel-art Live Activity / Dynamic Island, within what sideloaded apps allow.

---

## Requirements

- iPhone or iPad with iOS / iPadOS 18 or later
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
