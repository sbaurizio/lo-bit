"""Generates the Lo-Bit website (the static pages in website/).

Usage: python tools/website/gen.py website
Shared header and footer live here; assets (CSS, JS, images) are kept in website/assets/.
"""
import os, sys
OUT = sys.argv[1]
REPO = "https://github.com/sbaurizio/lo-bit"
SOURCE = "https://raw.githubusercontent.com/sbaurizio/lo-bit/main/altstore-source.json"
NAV = [("index.html","Home"),("features.html","Features"),("themes.html","Themes"),("install.html","Install"),("faq.html","FAQ")]
THEMES = [("holographic-night","Holographic Night","#3fd9ff"),("hero-pop","Hero Pop","#fee602"),("ember-dusk","Ember Dusk","#ffb347"),("sunset-shore","Sunset Shore","#ffb183")]

def page(fname, title, desc, body):
    nav = "".join(f'<a href="{h}"{" aria-current=\"page\"" if h==fname else ""}>{t}</a>' for h,t in NAV)
    sw = "".join(f'<button type="button" data-theme-set="{i}" style="--sw:{c}" title="{n} theme" aria-label="{n} theme"></button>' for i,n,c in THEMES)
    return f'''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<meta name="description" content="{desc}">
<link rel="icon" type="image/png" href="assets/icon.png">
<link rel="stylesheet" href="assets/site.css?v=7">
<script>try{{var t=localStorage.getItem("lobit-site-theme");if(t)document.documentElement.setAttribute("data-theme",t)}}catch(e){{}}</script>
</head>
<body>
<header class="site-header">
  <div class="wrap">
    <a class="brand" href="index.html"><img class="pixel" src="assets/icon.png" alt="">LO-BIT</a>
    <nav class="nav" aria-label="Main">{nav}</nav>
    <div class="theme-switch" role="group" aria-label="Site theme">{sw}</div>
  </div>
</header>
<main class="wrap">
{body}
</main>
<footer class="site-footer">
  <div class="wrap">
    <div>Lo-Bit &middot; open source under the <a href="{REPO}/blob/main/LICENSE">MPL-2.0</a> &middot; based on <a href="https://github.com/CassetteLab/cassette">Cassette</a></div>
    <div><a href="{REPO}">GitHub</a> &middot; <a href="{REPO}/releases/latest">Releases</a> &middot; <a href="{REPO}/issues">Report a bug</a></div>
  </div>
</footer>
<script src="assets/site.js?v=7"></script>
</body>
</html>
'''

def phone(caption, shot=None):
    inner = f'<img src="assets/screens/{shot}" data-full="assets/screens/{shot.replace(".png", "-large.png")}" alt="{caption} screen">' if shot else 'SCREENSHOT<br>COMING SOON'
    return f'<figure><div class="phone"><div class="screen">{inner}</div></div><figcaption>{caption}</figcaption></figure>'

home = f'''
<section class="hero">
  <div>
    <h1>LO-BIT</h1>
    <p class="tagline">A pixel-art music player for your own Navidrome, Subsonic and OpenSubsonic server.</p>
    <p class="dim">Free and open source &middot; iPhone with iOS 18 or later &middot; version 0.2.1</p>
    <div class="btn-row">
      <a class="btn" href="install.html">&#9654; Install</a>
      <a class="btn secondary" href="{REPO}">GitHub</a>
    </div>
  </div>
  <div class="hero-art">
    <div class="panel brackets pilot-frame">
      <img class="pixel" src="assets/pilot-anna.png" alt="Anna, the pixel-art pilot who sits next to the player" width="285" height="381">
      <div class="label"><span>Pilot Anna</span><span>Sync <span class="blink">&#9632;</span></span></div>
    </div>
    <span class="spark" style="top:-14px;left:12%"></span>
    <span class="spark" style="top:30%;right:-18px;animation-delay:.6s"></span>
    <span class="spark" style="bottom:18%;left:-18px;animation-delay:1.2s"></span>
  </div>
</section>

<section class="home-block">
  <h2 class="section-title">Every screen is pixel art</h2>
  <p class="lead">Bitmap fonts, grid-aligned icons, pixelated covers and scanlines, from the player to the settings.</p>
  <div class="phones">
    {phone("Player", "player.png")}
    {phone("Home", "home.png")}
    {phone("Album", "album.png")}
  </div>
</section>

<section class="story">
  <div class="story-art"><div class="panel brackets pilot-frame small"><img class="pixel" src="assets/pilot-susie.png" alt="Susie, the second built-in pilot" width="285" height="381"></div></div>
  <div class="story-text">
    <h2>A pilot sits next to the player</h2>
    <p>Anna or Susie blinks, sings along and glows with the music. You can import your own pilot, or keep the portrait completely still.</p>
    <p><a href="themes.html#pilots">Meet the pilots &rarr;</a></p>
  </div>
</section>

<section class="story flip">
  <div class="story-art">{phone("Downloads", "downloads.png")}</div>
  <div class="story-text">
    <h2>Your music stays with you offline</h2>
    <p>Download songs, albums and playlists with their lyrics and covers. When the server is out of reach, your downloads show up at once.</p>
    <p>Keep the original files, or convert only FLAC to save space.</p>
  </div>
</section>

<section class="home-block">
  <h2 class="section-title">Four built-in themes</h2>
  <p class="lead">Tap one to see this site in it. Theme packs you make or download change the app the same way.</p>
  <div class="theme-strip" role="group" aria-label="Preview a theme">
    {''.join(f'<button type="button" data-theme-set="{i}" style="--sw:{c}"><span class="chip"></span>{n}</button>' for i,n,c in THEMES)}
  </div>
</section>

<section class="story">
  <div class="story-text">
    <h2>Your server, your rules</h2>
    <p>Lo-Bit talks only to your own Navidrome, Subsonic or OpenSubsonic server. No accounts, no tracking; your password stays in the iOS Keychain.</p>
    <p>FLAC, MP3, AAC, WAV, Ogg Vorbis and Opus play as they are, streamed or downloaded.</p>
  </div>
  <div class="story-text">
    <h2>Free and open source</h2>
    <p>Lo-Bit is released under the MPL-2.0 and builds on <a href="https://github.com/CassetteLab/cassette">Cassette</a> by Mathieu Dubart. The code, the themes and the pilot tools are all on GitHub.</p>
    <p><a href="features.html">See every feature &rarr;</a></p>
  </div>
</section>

<section class="home-block get-it panel brackets">
  <h2>Get Lo-Bit</h2>
  <p>Lo-Bit is not on the App Store: you install it yourself, for free, with your own Apple ID. It is made for iPhone; on iPad it runs, but it is only lightly supported.</p>
  <div class="btn-row">
    <a class="btn" href="install.html">&#9654; Install guide</a>
    <a class="btn secondary" href="{REPO}/releases/latest">Download the .ipa</a>
  </div>
</section>
'''

features = f'''
<section class="page-head">
  <h1>What Lo-Bit does</h1>
  <p>A complete music client for your self-hosted library, drawn in pixel art.</p>
</section>

<section class="story">
  <div class="story-text">
    <h2>Playback</h2>
    <ul class="pixel-list">
      <li>FLAC, MP3, AAC, WAV, Ogg Vorbis and Opus, streamed or downloaded</li>
      <li>Background playback, lock screen and Control Center controls, AirPlay</li>
      <li>Queue, shuffle, repeat and endless smart shuffle</li>
      <li>ReplayGain and crossfade</li>
    </ul>
  </div>
  <div class="story-art">{phone("Player", "player.png")}</div>
</section>

<section class="story">
  <div class="story-art">{phone("Songs", "songs.png")}</div>
  <div class="story-text">
    <h2>Library</h2>
    <ul class="pixel-list">
      <li>Artists, albums, songs, playlists and favorites from your server</li>
      <li>Search, filters and sorting in playlists and songs</li>
      <li>Synced and plain lyrics</li>
      <li>Tap the artist or album in the player to open it on top</li>
    </ul>
  </div>
</section>

<section class="story">
  <div class="story-text">
    <h2>Offline</h2>
    <ul class="pixel-list">
      <li>Download songs, albums and playlists in their original format, MP3 or Opus</li>
      <li>Convert only FLAC files and keep the others as they are</li>
      <li>When the server is out of reach, your downloads show up at once</li>
      <li>Lyrics and covers are saved with every download</li>
    </ul>
  </div>
  <div class="story-art">{phone("Downloads", "downloads.png")}</div>
</section>

<section class="home-block">
  <h2 class="section-title">And also</h2>
  <dl class="extras panel">
    <div><dt>ListenBrainz</dt><dd>Scrobbling and recommendations.</dd></div>
    <div><dt>Internet radio</dt><dd>Play the radio stations saved on your server.</dd></div>
    <div><dt>Reverse proxies</dt><dd>Custom HTTP headers for servers behind a proxy.</dd></div>
    <div><dt>Readable font</dt><dd>Swap the bitmap font for the system font.</dd></div>
    <div><dt>Reduce motion</dt><dd>Turn off scanline sweeps, animated bars and the pilot's animations.</dd></div>
    <div><dt>Nine languages</dt><dd>English, Italian, German, French, Spanish, Greek, Japanese and Chinese (Simplified and Traditional).</dd></div>
  </dl>
</section>
'''

def theme_card(tid, name, p, blurb):
    cols = "".join(f'<span style="background:{c}"></span>' for c in p)
    bg,bg2,panel,line,hi,acc,acc2,text,dim,grid = p
    style = f"--tbg2:{bg2};--tpanel:{panel};--tline:{line};--taccent:{acc};--taccent2:{acc2};--ttext:{text}"
    return f'''<div class="panel theme-card">
    <h3>{name}</h3><p class="dim">{blurb}</p>
    <div class="swatches">{cols}</div>
    <div class="mini" style="{style}"><div class="t">Song title</div><div class="a">Artist name</div><div class="bar"></div></div>
    <div class="btn-row" style="margin-top:16px"><button class="btn secondary" type="button" data-theme-set="{tid}">Try it here</button></div>
  </div>'''

PAL = {
 "holographic-night": ["#080b20","#1a2463","#1a2463","#3348b8","#e6fbff","#3fd9ff","#ff5ac0","#e6fbff","#3fd9ff","#121a4a"],
 "hero-pop": ["#0b0a12","#262131","#262131","#4a6aa0","#f9f8f7","#fee602","#e8394a","#f9f8f7","#9db4d8","#1a1726"],
 "ember-dusk": ["#1a1218","#3d2835","#35222e","#6e4a5a","#fff1d6","#ffb347","#ff7a6b","#f5e6cf","#d9b08c","#2e1e29"],
 "sunset-shore": ["#1c1220","#3c2733","#2e1d2c","#7e567e","#fdfade","#ffb183","#f09fd0","#fbe9ef","#c9a2c4","#29192a"],
}
themes = f'''
<section class="page-head">
  <h1>Pick your colours</h1>
  <p>Lo-Bit ships with four themes. Try them on this site with the squares at the top right.</p>
</section>

<h2 class="section-title">Built-in themes</h2>
<div class="grid cols-2">
  {theme_card("holographic-night","Holographic Night",PAL["holographic-night"],"Deep blue night with cyan and magenta neon. The default.")}
  {theme_card("hero-pop","Hero Pop",PAL["hero-pop"],"Comic-book yellow and red on ink black.")}
  {theme_card("ember-dusk","Ember Dusk",PAL["ember-dusk"],"Warm amber and coral, like the last light of a campfire.")}
  {theme_card("sunset-shore","Sunset Shore",PAL["sunset-shore"],"Dusk plum with sunset peach and pink.")}
</div>

<h2 class="section-title" id="pilots">Pilots</h2>
<div class="grid cols-2 pilot-grid">
  <div class="panel pilot-card">
    <img class="pixel" src="assets/pilot-anna.png" alt="Anna" width="190" height="254">
    <div><h3>Anna</h3><p>The original pilot. Headset on, she blinks, sings along and her headset glows with the beat.</p></div>
  </div>
  <div class="panel pilot-card">
    <img class="pixel" src="assets/pilot-susie.png" alt="Susie" width="190" height="254">
    <div><h3>Susie</h3><p>Teal and red hair, star clip, big smile. She drops her jaw when the chorus hits.</p></div>
  </div>
</div>
<p class="note" style="margin-top:24px">Pilots can be switched off, kept still, or moved to the other side of the player in Settings &rarr; Appearance &rarr; Pilot.</p>

<h2 class="section-title">Make your own</h2>
<div class="panel">
  <p>A theme pack is a small zip (<code>.lobittheme</code>) with a <code>theme.json</code>: ten colours, an optional font and an optional pilot. A pilot-only pack (<code>.lobitpilot</code>) adds just a pilot.</p>
  <p>Import them from Settings &rarr; Appearance &rarr; Theme or Pilot.</p>
  <div class="btn-row">
    <a class="btn" href="{REPO}/blob/main/theme-packs/README.md">Theme pack format</a>
    <a class="btn secondary" href="{REPO}/blob/main/docs/guides/creating-themes-and-pilots.md">Step-by-step guide</a>
  </div>
</div>
'''

install = f'''
<section class="page-head">
  <h1>Get Lo-Bit</h1>
  <p>Lo-Bit is not on the App Store. You install it yourself, for free, with your own Apple ID. Pick one of the two ways below.</p>
</section>

<p class="dim before">Before you start: an iPhone with iOS 18 or later, an Apple ID, and a running Navidrome, Subsonic or OpenSubsonic server.</p>

<div class="grid cols-2 top">
  <div class="panel brackets">
    <h3>From your iPhone</h3>
    <p class="dim">With AltStore or SideStore. Updates arrive by themselves.</p>
    <ol class="steps">
      <li>Install <a href="https://sidestore.io">SideStore</a> or <a href="https://altstore.io">AltStore</a>.</li>
      <li>Open the Sources tab and add this source:
        <div class="code"><code id="src">{SOURCE}</code><button type="button" data-copy="src">Copy</button></div>
      </li>
      <li>Install Lo-Bit from the source.</li>
    </ol>
  </div>
  <div class="panel">
    <h3>From a computer</h3>
    <p class="dim">With Sideloadly, on Windows or macOS.</p>
    <ol class="steps">
      <li>Download the Lo-Bit <code>.ipa</code> from the <a href="{REPO}/releases/latest">latest release</a>.</li>
      <li>Install <a href="https://sideloadly.io">Sideloadly</a> and connect your iPhone.</li>
      <li>Drop the .ipa into Sideloadly, sign in with your Apple ID and start.</li>
    </ol>
  </div>
</div>

<h2 class="section-title">Then</h2>
<div class="panel">
  <ol class="steps">
    <li>Open Lo-Bit and enter your server address, username and password.</li>
    <li>Pick a theme and a pilot in Settings &rarr; Appearance.</li>
    <li>Press play.</li>
  </ol>
</div>

<h2 class="section-title">Good to know</h2>
<div class="panel">
  <ul class="pixel-list">
    <li>Lo-Bit is made and tested for iPhone. iPad is only lightly supported: it runs, but the layout may have rough edges.</li>
    <li>With a free Apple ID the app must be refreshed every 7 days, and you can have at most 3 sideloaded apps (AltStore or SideStore counts as one).</li>
    <li>CarPlay needs an entitlement that sideloaded apps do not get.</li>
  </ul>
</div>
'''

def qa(q, a):
    return f'<details class="panel"><summary>{q}</summary><div class="answer">{a}</div></details>'
faq = f'''
<section class="page-head">
  <h1>Questions</h1>
</section>
{qa("Which servers does Lo-Bit work with?", "<p>Navidrome and any server that speaks the Subsonic or OpenSubsonic API. Lo-Bit is not affiliated with the Navidrome project.</p>")}
{qa("Is it free?", "<p>Yes. Lo-Bit is free and open source under the Mozilla Public License 2.0. There are no ads, accounts or analytics.</p>")}
{qa("Why is it not on the App Store?", "<p>Lo-Bit is a hobby project distributed as an unsigned .ipa. You install it with your own Apple ID through SideStore, AltStore or Sideloadly. See <a href='install.html'>Install</a>.</p>")}
{qa("Does it work offline?", "<p>Yes. Download songs, albums or playlists, and they play with their lyrics and covers when your server cannot be reached.</p>")}
{qa("Which audio formats are supported?", "<p>FLAC, MP3, AAC/ALAC, WAV, AIFF, Ogg Vorbis and Opus play directly. Rarer formats are converted by your server while streaming.</p>")}
{qa("Do I have to reinstall it every week?", "<p>With a free Apple ID the signature lasts 7 days. SideStore and AltStore can refresh it from the phone; with Sideloadly you install the same .ipa again, also over Wi-Fi. Your downloads and settings stay as long as you refresh before it expires.</p>")}
{qa("Does it run on iPad?", "<p>It runs on iPad, but iPad is only lightly supported: Lo-Bit is designed and tested for iPhone, so expect rough edges on the larger screen.</p>")}
{qa("Can I make my own theme or pilot?", "<p>Yes. Follow the <a href='{REPO}/blob/main/docs/guides/creating-themes-and-pilots.md'>guide</a> and import the pack in Settings &rarr; Appearance.</p>")}
{qa("What is Cassette?", "<p>Lo-Bit is built from <a href='https://github.com/CassetteLab/cassette'>Cassette</a> by Mathieu Dubart, a native Swift Subsonic client. Lo-Bit is a separate project and is not affiliated with CassetteLab; please report Lo-Bit issues to <a href='{REPO}/issues'>Lo-Bit</a>.</p>")}
{qa("Who makes Lo-Bit?", "<p>Lo-Bit is developed by <a href='https://github.com/sbaurizio'>sbaurizio</a> with the help of AI coding assistants: <a href='https://www.anthropic.com/claude'>Claude</a> by Anthropic and DeepSeek models through <a href='https://opencode.ai'>OpenCode</a>. Every change is reviewed before it lands. Thanks to the Cassette contributors, the Navidrome team and the OpenSubsonic community.</p>")}
'''

pages = [
 ("index.html","Lo-Bit — pixel-art music player for Navidrome","A free, open-source pixel-art music player for Navidrome, Subsonic and OpenSubsonic servers, for iPhone and iPad.",home),
 ("features.html","Features — Lo-Bit","Everything Lo-Bit does: playback, library, offline downloads and more.",features),
 ("themes.html","Themes & pilots — Lo-Bit","Lo-Bit's built-in themes and pilots, and how to make your own.",themes),
 ("install.html","Install — Lo-Bit","How to install Lo-Bit with SideStore, AltStore or Sideloadly.",install),
 ("faq.html","FAQ — Lo-Bit","Frequently asked questions about Lo-Bit.",faq),
]
for f,t,d,b in pages:
    open(os.path.join(OUT,f),"w",encoding="utf-8",newline="\n").write(page(f,t,d,b))
print("ok")
