# Lo-Bit theme packs

A theme pack is a ZIP archive with the extension `.lobittheme` that gives Lo-Bit its own palette
and, optionally, a pixel font (and future images). A pack that ships only a pilot can omit the
palette and uses the extension `.lobitpilot` (see [Pilots](#pilots)). Format version 1 is
implemented by `ThemePackImporter` (`LoBit/Theme/Store/ThemePackImporter.swift`) and
`ThemeManifest` (`LoBit/Theme/Model/ThemeManifest.swift`).

A complete, ready-to-zip example lives in [`examples/ember-dusk/`](examples/ember-dusk/theme.json);
its palette and contrast ratios are listed [below](#example-pack-ember-dusk).

Contents: [Pack layout](#pack-layout) · [`theme.json` fields](#themejson-fields) · [Optional font](#optional-font) · [Optional images](#optional-images) · [Pilots](#pilots) · [Limits](#limits) · [Zipping a pack](#zipping-a-pack) · [Importing in the app](#importing-in-the-app) · [Validation errors](#validation-errors-you-may-see) · [Example pack: Ember Dusk](#example-pack-ember-dusk)

## Pack layout

```
theme.json            required, at the root of the archive
fonts/Name.ttf        optional, referenced by the theme.json "font" entry
images/anything.png   optional PNG files (reserved for future use, see below)
pilot/base.png        optional pilot frames, referenced by the "pilot" entry (see Pilots)
```

- `theme.json` must be at the **root** of the ZIP: `theme.json`, not `folder/theme.json`.
- Only these files are accepted: `theme.json`, `fonts/*.ttf` or `fonts/*.otf`,
  `images/*.png`, and pilot frames `pilot/*.png` (all validated as 95 × 127 opaque frames, see
  [Pilots](#pilots)). Any other file rejects the pack with `unexpected file "<path>"`.
- Entry paths must be relative and use `/` (forward slashes). An entry path is rejected if it is
  empty, longer than 512 UTF-8 bytes, starts with `/` or `\`, contains `\`, contains a NUL byte,
  has an empty path component, `.` or `..`, contains `:` in any component, or contains control
  characters (`0x00`–`0x1F`, `0x7F`). Directory entries are allowed (they still follow the path
  rules) and are ignored.
- The ZIP must be a single-volume ZIP without encryption, without ZIP64, using stored (method 0)
  or deflate (method 8) compression — any normal ZIP created by Windows, macOS or `zip` works.
  Multi-volume, encrypted and ZIP64 archives are rejected. CRC-32 checksums are verified and
  duplicate entries are rejected.
- Installed packs are copied to `Application Support/Lo-Bit/Themes/<id>/`. Importing a pack with
  the same `id` replaces the installed pack and applies it (a pilot-only pack adds its pilot
  instead; it has no theme to apply); a user-imported pack can be removed from the Theme screen
  (the built-in themes cannot).

## `theme.json` fields

`theme.json` must be UTF-8 JSON. Unknown extra keys are ignored by the decoder; do not rely on
them.

| Key | Type | Required | Rules |
|---|---|---|---|
| `format` | integer | yes | Must be `1`. Any other value fails with `Theme pack format <n> is not supported (only format 1 is supported).` |
| `id` | string | yes | 1–40 characters, only lowercase letters `a`–`z`, digits `0`–`9` and `-`. Used as the folder name under `Application Support/Lo-Bit/Themes/`. The ids of the built-in themes (`holographic-night`, `hero-pop`, `ember-dusk`, `sunset-shore`) are reserved. Keep it stable across releases so re-importing replaces the old pack. |
| `name` | string | yes | Display name shown on the Theme screen. |
| `author` | string | yes | Author name; shown on the Theme screen under "Pack contents". |
| `version` | string | yes | Free-form version string (for example `"1.0"`); shown as `Imported pack · v<version>`. |
| `palette` | object | yes, unless `pilot` is present | Exactly the ten colour tokens below, all required, each a `#rrggbb` string. A pack with a `pilot` object may omit `palette` and become a pilot-only pack (see [Pilot-only packs](#pilot-only-packs-lobitpilot)). A pack with neither `palette` nor `pilot` fails with `theme.json is not valid: missing field palette`. |
| `font` | object | no | `{ "file": "fonts/Name.ttf", "postScriptName": "Name-Regular" }`. Both fields are required when the object is present. See [Optional font](#optional-font). |
| `pilot` | object | no | `{ "id": "kai", "name": "Kai", "frames": { "base": "pilot/base.png", ... }, "sparkles": [[x, y], ...] }`: adds a playable pilot portrait. Only `id`, `name` and `frames.base` are required. See [Pilots](#pilots). |

Missing top-level fields fail with `missing field <name>` (except `palette`, which may be omitted
when `pilot` is present). A missing palette token fails with
`theme.json is missing the palette token "<token>".`

### Colours

Every palette value is exactly 7 characters: `#` followed by six hexadecimal digits
(`#rrggbb`). Lowercase is recommended; the parser accepts upper- or lowercase hex digits.
Shorthand (`#rgb`), alpha (`#rrggbbaa`) and colour names are rejected with
`theme.json has an invalid palette colour (expected #rrggbb).`

### Palette tokens

The table says what each token colours in the app (from `LoBit/Theme/` and the pixel views).
For text roles the minimum needed contrast is given in [Contrast](#contrast).

| Token | What it colours |
|---|---|
| `bg` | Screen background base (under the 32-pt background grid). One of the two checker colours in panels (with `panel`), and the fill behind text fields and pixel dialogs (dialog backdrop at 85% opacity). Primary button label text (on `accent`) and primary play-button glyph (on `accent`); fill of secondary and destructive buttons; toggle switch fill when off and knob when on; selected checkbox checkmark and unselected checkbox fill; selected card/theme artwork background. Also in the cover-art palette. |
| `bg2` | Empty/unfilled segments of seek, volume and progress bars, and the track behind the mini player progress line. Pressed-row highlight in dropdown menus and action sheets. Placeholder fill of covers while loading, when there is no cover, or when "Original covers" has no image to show; placeholder fill of avatar/artwork squares. Some card fills. Also in the cover-art palette. |
| `panel` | Checkered panel fill: 2-pt cells alternating with `bg` inside `PixelPanel` (settings sections, cards, dialogs, menus, tab bar, mini player) and the cover placeholder checker. Checker foreground in the Theme preview artwork. Also in the cover-art palette. |
| `line` | 2-pt borders of panels and text fields (unfocused), toggle border and knob when off, disabled menu/button text, the dashed rule beside section headers, borders around covers and artwork squares, navigation chevrons, unselected checkbox border, and separators in several screens. Decorative line colour, not a text colour. Also in the cover-art palette. |
| `hi` | Bright highlight: 3-pt inner bevel stroke on primary buttons, toggle border when on, the slow holographic sweep band over artwork (14% opacity), stars in the Theme preview, and highlight text/icons in some screens. Also in the cover-art palette. |
| `accent` | Primary accent: section header text, `.tint` of system controls (pickers, selection, links), corner brackets on hero panels, primary button fill (with `bg` text and `hi` bevel), secondary button text and border, filled segments of seek/volume/progress bars, toggle switch fill when on, selected checkbox/radio fill, focused text field border and eye icon, many pixel icons and checkmarks, selected menu row. Scanline sweep band (6% opacity). Also in the cover-art palette. |
| `accent2` | Secondary accent and alert colour: 2-pt drop shadow of the big screen title, selected tab bar icon and label, seek-bar head segment (next to the filled `accent`), playing indicators (playing track row, `StepEqualizer` bars), error and warning text and borders, destructive buttons/actions ("Remove pack", destructive dialog button), outline around the selected theme card, caret in text fields, lower half of the sun and stars in the Theme preview. Also in the cover-art palette. |
| `text` | Primary text on `bg`, `panel` and `bg2`: titles, rows, labels, lyrics, dialog titles, toggle labels, menu labels. Default colour of `PixelIcon` when no colour is passed. Also in the cover-art palette. |
| `dim` | Secondary text: subtitles, metadata (artist, album, year), captions, hints, field labels, text field placeholder (at 65% opacity), unselected tab bar icon and label, muted icons and chevrons, disabled secondary text. Also in the cover-art palette. |
| `grid` | Background grid lines: 2-pt lines on the 32-pt tile in `PixelGridBackground`, blended at 55% over `bg`. At full opacity it draws 2-pt row dividers (`PixelDivider`), dividers in menus, dialogs and lyrics, and subtle outlines around some cards. Also in the cover-art palette. |

All ten tokens also affect artwork: `PixelatedImage` downsamples every cover to 48×48, dithers
it with a 4×4 Bayer matrix and maps each pixel to the nearest of the ten palette colours, in the
order `bg`, `bg2`, `panel`, `line`, `hi`, `accent`, `accent2`, `text`, `dim`, `grid`.

The Theme preview artwork uses palette slots directly: `bg` as its background, `accent2`,
`hi` and `dim` as stars, `accent` for the upper sun, `accent2` for the lower sun, `line` for the
horizon, and `panel` for the foreground checker.

### Contrast

Keep these pairs at **≥ 4.5:1** (WCAG 2.1 contrast ratio, sRGB relative luminance):

- `text` on `bg`, `panel` and `bg2` (primary text on screens, panels and cards).
- `dim` on `bg`, `panel` and `bg2` (secondary text, captions, placeholders).
- `accent` and `accent2` on `bg`, `panel` and `bg2` (section headers, selected labels, icons,
  error messages, playing indicators).
- `bg` on `accent` (primary button label text on the accent fill; also the play-button glyph).

`line`, `grid` and `panel` are decorative borders, grid lines and checker fills rather than text,
so a lower contrast against `bg` is expected (the built-in theme has roughly 2.5:1 for `line`
and 1.2:1 for `grid`). Still keep `panel` visibly distinct from `bg` for the checker and `line`
readable as a border.

## Optional font

Omit `"font"` to use the built-in VT323 pixel font. To ship a font, add a `fonts/` folder to the
pack and a `font` object to `theme.json`:

```json
"font": {
  "file": "fonts/MyPixel-Regular.ttf",
  "postScriptName": "MyPixel-Regular"
}
```

- `file`: path relative to the pack root, starting with `fonts/`, no leading `/`, no `..`, no
  `\`, at least two path components, and ending in `.ttf` or `.otf` (case-insensitive). The file
  must exist in the archive. Each font file is at most **8 MiB** (8,388,608 bytes).
- `postScriptName`: 1–128 characters, no control characters (`0x00`–`0x1F`, `0x7F`). This is the
  PostScript name CoreText registers and the app passes to `.custom(_:fixedSize:)`; use
  `fc-scan` / Font Book / `otfinfo` to read the real PostScript name of the font.
- On import the font is registered with CoreText (`CTFontManagerRegisterFontsForURL`, process
  scope). If the file cannot be registered the import fails with
  `The font "<postScriptName>" could not be registered.` A pack with a broken or missing font is
  skipped at launch.
- The font must allow embedding/use with the app (for example the SIL Open Font License). The
  user's "Readable font" switch always replaces the theme font with the system font.

## Optional images

An `images/` folder may contain PNG files. In format 1 the importer **validates and installs**
them, but the app does not render pack images yet; the format reserves `images/cover-frame.png`
(cover frame). (`images/pilot.png` was mentioned as a pilot portrait reservation in early
format 1 notes, but pack pilots are supplied through the `pilot` object instead: see
[Pilots](#pilots).) Any `images/<name>.png` is accepted by the importer.

Rules checked on import:

- Only files under `images/` with the `.png` extension (case-insensitive) are allowed.
- Each file must be a real PNG: 8-byte PNG signature, first chunk is IHDR, width and height > 0.
- Each image file is at most **1 MiB** (1,048,576 bytes), and width and height are each at most
  **2048 px** (larger files fail with `The image <path> exceeds the allowed size.`).

Omit the folder if you do not need images: a pack with only `theme.json` is valid.

## Pilots

A **pilot** is the pixel-art character portrait shown in the player next to the cover (and
cropped in the mini player). Lo-Bit ships two built-in pilots, **Anna** and **Susie**; a theme
pack can add **one more**. The pilot is chosen independently from the theme (palette and font):
the user can combine any style with any installed pilot on **Settings → Appearance → Pilot**.

While a pack with a pilot is installed, its pilot appears in the pilot picker next to Anna and
Susie. In the app its id is `pack:<themeId>:<pilotId>` (for example `pack:kai-pack:kai`), so two
packs can both define a `kai` without clashing. Removing the pack removes its pilot; if it was
selected, the app switches back to Anna.

### Adding a pilot to `theme.json`

Add an optional `pilot` object at the root of `theme.json`:

```json
"pilot": {
  "id": "kai",
  "name": "Kai",
  "frames": {
    "base": "pilot/base.png",
    "blink": "pilot/blink.png",
    "sing": "pilot/sing.png",
    "glow": "pilot/glow.png"
  },
  "sparkles": [[6, 18], [86, 24]]
}
```

| Key | Type | Required | Rules |
|---|---|---|---|
| `id` | string | yes | 1–40 characters, only lowercase letters `a`–`z`, digits `0`–`9` and `-`. Not `anna`, `susie` or `none` (reserved for the built-in pilots and "No pilot"). Keep it stable: it becomes part of `pack:<themeId>:<pilotId>`. |
| `name` | string | yes | 1–24 characters; the display name shown in the pilot list and on the pilot screen (`PILOT KAI`). |
| `frames` | object | yes | `base` is required; `blink`, `sing` and `glow` are optional. Each value is a path relative to the pack root that must start with `pilot/` and end in `.png` (for example `pilot/base.png`), with no `..`, `\`, leading `/`, `:` or empty components. |
| `sparkles` | array | no | 0–8 points `[x, y]` with integer coordinates inside the 95 × 127 frame (`0 ≤ x ≤ 94`, `0 ≤ y ≤ 126`). Drawn by the app like Anna's sparkles around the portrait. Omit for no sparkles. |
| `face` | array | no | `[x, y, size]`: a square around the face in sprite pixels, used where the pilot is shown as a small avatar (mini player, queue). `size` at least 16 and the square inside the 95 × 127 frame. Anna uses `[22, 38, 40]`, Susie `[14, 30, 50]`. Omitted: `[12, 24, 56]`, a large square in the upper middle. |

A `pilot` object without `frames.base` is rejected: `base` is always needed; the other three
frames are optional and the animation falls back to `base` when one is missing.

### Pilot frames

Every frame (`base`, `blink`, `sing`, `glow`) must be:

- a real **PNG** image;
- exactly **95 × 127 pixels**;
- **fully opaque** (no alpha channel, or every pixel has alpha 255);
- at most **256 KiB** (262,144 bytes);
- stored inside the pack under `pilot/`, ending in `.png`, with a safe relative path: `/`
  separators, no leading `/` or `\`, no `\`, no `..`, no empty/`.`/`..` path components, no `:`
  or control characters, at most 512 UTF-8 bytes, and at least one character before `.png`
  (`pilot/base.png` and similar).

Frames are displayed **as-is** with nearest-neighbour scaling — there is no palette step and no
re-colouring, so they keep their exact pixels and colours (the tool below produces a 32-colour
pixel-art sprite, but any opaque 95 × 127 PNG works). Keep `preview.png` out of the pack: every
file under `pilot/` must be a valid 95 × 127 opaque PNG frame and the importer only expects the
frames referenced in `theme.json`; any other file is rejected as an unexpected or invalid file.

What the frames do (same timing as the built-in pilots):

| Frame | When it is shown |
|---|---|
| `base` | Always the resting portrait (idle and playing). |
| `blink` | Briefly flashes every few seconds while idle (eyes closed). |
| `sing` | While music is playing, alternates with `base` once per second (open mouth). |
| `glow` | While music is playing, alternates with `base`/`sing` every half second (lit accessory). |

With **Reduce Motion** turned on (Settings → Appearance, or the system setting), the app shows
`base` only; sparkles stop too. Sparkles are drawn by the app from the `sparkles` points, not
baked into a frame; put them on the background around the head.

### Preparing a pilot drawing

You need one character drawing; the tool turns it into all the frames at once. Concept-art
generators (for example Nano Banana) work well if you ask for:

- **Head-and-shoulders or waist-up portrait**, one character filling most of the frame with a
  large head. The sprite is only 95 × 127 pixels, so a tight portrait keeps the eyes and mouth
  several pixels wide and the outlines crisp; a full-body drawing shrinks the face to a blur.
- **3/4 view** (slight turn, both eyes visible and roughly level). Avoid pure profile: one eye
  hidden makes the blink boxes awkward.
- **Plain flat dark background**, no scenery, text, props, signatures or borders; strong
  contrast between background, hair and skin.
- **Bold clean outlines and big simple shapes**; avoid tiny details, fine textures, film grain,
  soft gradients and dithering. They disappear or turn to noise when reduced to 95 × 127.
- A clear **friendly or open-mouth smile** (something to darken for `sing`), and an accessory
  with a few bright lights (headset, visor, headphones) for `glow`.
- **Pixel-art style sources give the crispest result**: "16-bit pixel art sprite, flat colours,
  hard edges" comes out sharp; painted or soft images still work but lose detail in quantisation.
  `--saturation 1.25` can bring back life to a dull result.

### Making pilot frames with the tool

[`tools/pilots/make-sprite.py`](../tools/pilots/make-sprite.py) needs Python 3 and Pillow
(`python -m pip install Pillow`). Run it from the repository root in Command Prompt. It writes
all frames plus `preview.png` to `--out` (default `theme-packs/build/pilot`, which is
gitignored — **do not commit generated frames**).

1. **Crop and base frame.** With no extra options the tool takes a 3:4 head-and-shoulders crop
   centred on the upper third of the drawing, optionally boosts `--saturation`, resizes with a
   box filter to 95 × 127, quantises to 32 colours (MAXCOVERAGE + k-means, no dither) and writes
   `base.png` and `preview.png`:

   ```
   python tools/pilots/make-sprite.py my-pilot.png --out theme-packs/build/my-pilot
   ```

   Open `preview.png` and check the framing. If the head is too small or off-centre, pass an
   explicit crop in source-image pixels, `--crop x0,y0,x1,y1` (left, top, right, bottom; right
   and bottom are exclusive), for example `--crop 190,75,760,835`.

2. **Find the boxes in sprite pixels.** Open `base.png` from the output folder zoomed in
   (800 % or more with nearest-neighbour filtering, or use any pixel-art editor that shows the
   cursor's x/y pixel coordinates). Coordinates are for the 95 × 127 frame: `x` runs 0–94 from
   the left, `y` runs 0–126 from the top. Read the coordinates from `base.png`, **not** from the
   original drawing:
   - **Eyes:** one box around each whole eye (white, iris, pupil and lash outline included):
     `x0,x1,y0,y1` with inclusive columns `x0..x1` and rows `y0..y1`. Separate the two boxes
     with `;`: `--eyes "21,34,47,58;43,56,44,53"`.
   - **Skin sample:** a small all-skin patch such as a cheek or forehead away from eyes, mouth
     and hair: `--skin-sample x0,y0,x1,y1` inclusive (`--skin-sample 28,38,58,64`). Its most
     common colour is the skin tone used to erase the eyes. If omitted, the tool samples the
     most common colour inside the eye boxes themselves; giving an explicit cheek sample is
     safer on unusual art.
   - **Mouth (recommended: `--jaw`):** a box around the whole mouth, split at the row where the
     lower lip / tongue starts: `--jaw x0,x1,ysplit,y1` inclusive, for example
     `--jaw 33,47,68,74`. For `sing.png` the lower part of the mouth drops by 2 rows (add a fifth
     number, 1–4, to change it) and the gap becomes the dark mouth interior, so the mouth opens
     wider. This works best when `base.png` has a closed or slightly open mouth.
     The older `--mouth x0,x1,y` only paints one dark row across the mouth; on a drawing whose
     mouth is already open it looks like a black line flickering on and off.
   - **Glow:** a box around the lit accessory (for example her headset ear cup):
     `--glow x0,x1,y0,y1` inclusive, for example `--glow 62,86,30,66`. The tool brightens the
     yellow and cyan/teal light colours inside the box 45 % toward white (like the built-in
     pilots' glow); background, hair and skin in the box stay untouched. If your accessory uses
     other colours, list the palette colours to brighten with `--glow-colors "#rrggbb,#rrggbb"`
     (pick them from `base.png`; each is matched to the nearest 32-colour palette entry). If a
     box contains no yellow/teal light and no `--glow-colors` is given, the tool warns and
     brightens every pixel in the box instead.

3. **Generate all frames.** Add the options and run again (the Susie example uses the local
   concept art in `design-prototypes/_refs/`; it is not committed to the repository):

   ```
   python tools/pilots/make-sprite.py design-prototypes/_refs/susie-concept-03.png --out theme-packs/build/susie --crop 190,75,760,835 --eyes "21,34,47,58;43,56,44,53" --skin-sample 28,38,58,64 --jaw 33,47,68,74 --glow 62,86,30,66
   ```

   On Windows Command Prompt you can split a long command with `^` at the end of each line, or
   keep it on one line as above. `--skin-sample` can be left out if the default works. Run
   `python tools/pilots/make-sprite.py --help` for every option.

   What the tool writes:
   - `base.png` — the 32-colour sprite.
   - `blink.png` (with `--eyes`) — inside each eye box, every pixel that is not skin or hair
     becomes the sampled skin colour, then a 1-px lash line in the darkest palette colour is
     drawn across the lower-middle of the box with its ends raised 1 px. Skin colours close to
     the sample and hair-like colours that continue from outside the box are kept.
   - `sing.png` (with `--jaw`) — the lower lip and tongue move down and the gap is filled with the
     darkest red already used around the mouth (with `--mouth`: one row painted dark red).
   - `glow.png` (with `--glow`) — the accessory lights in the box are brightened 45 % toward
     white.
   - `preview.png` — always written: all generated frames side by side at 4×, plus a zoomed
     (up to 10×) face strip cropping the union of the eye and mouth boxes so you can check the
     blink and sing changes closely.

4. **Check `preview.png` and iterate.** Every run overwrites the PNGs in `--out`. Common fixes:
   - *Blink leaves eye colour outside the lash line:* widen the `--eyes` box.
   - *Blink erases an eyebrow, fringe or skin shadow:* narrow or move the box; keep hair
     outside the boxes where possible.
   - *Skin tone looks wrong (blink patch a different colour from the face):* move
     `--skin-sample` onto plain cheek/forehead skin.
   - *Sing moves the chin or misses part of the lip:* adjust the `--jaw` box and the split row by
     a pixel and rerun.

   **Redoing the frames of a pilot you already made.** Give the tool your existing `base.png`
   (95 × 127) instead of the drawing: it is used exactly as it is, and only the frames you ask
   for are generated, for example
   `python tools/pilots/make-sprite.py mypack\pilot\base.png --out theme-packs/build/fix --jaw 33,47,68,74`.
   Copy the new `sing.png` into the pack's `pilot/` folder and zip the pack again.
   - *Glow has a visible bright rectangle or too little change:* tighten `--glow` to the
     accessory; or use `--glow-colors` to pick the lit palette colours.
   - *Colours look muddy:* try `--saturation 1.2` or `1.3`.
   - *Composition is off:* adjust `--crop`.
   The tool also warns if the crop is smaller than 95 × 127 (the frame gets upscaled and looks
   soft) or if an old `blink.png`/`sing.png`/`glow.png` in `--out` was not regenerated by the
   current options — use a fresh output folder or delete stale frames before zipping.

### Packing and importing a pilot

Copy **only** the frames you want (`base.png`, optionally `blink.png`, `sing.png`, `glow.png`)
into `pilot/` inside your pack folder; do not copy `preview.png`. Add the `pilot` object to
`theme.json` (paths `pilot/base.png`, …), zip the **contents** of the pack folder as described
in [Zipping a pack](#zipping-a-pack) (for a pack with a pilot, select `theme.json` and the
`pilot` folder together with any `fonts`/`images` folders, not the outer folder), rename to
`.lobittheme` (or `.lobitpilot` if the pack has no `palette`), and import it on the device under
**Settings → Appearance → Theme → Import theme pack…** or **Settings → Appearance → Pilot →
Import pilot…**. Choose your pilot under **Settings → Appearance → Pilot**; it appears next to
Anna and Susie while the pack is installed. Removing the pack removes the pilot from the list
(and switches back to Anna if it was selected).

### Pilot-only packs (.lobitpilot)

A pack that declares a `pilot` object may omit `palette` from `theme.json`: it is then a
**pilot-only pack**. Its `theme.json` has `format`, `id`, `name`, `author`, `version` and the
`pilot` object, with no `palette`:

```json
{
  "format": 1,
  "id": "kai-pack",
  "name": "Kai",
  "author": "You",
  "version": "1.0",
  "pilot": {
    "id": "kai",
    "name": "Kai",
    "frames": { "base": "pilot/base.png" }
  }
}
```

Pilot-only packs use the extension `.lobitpilot`; it is the same ZIP format with the same pack
layout, limits and path rules as a `.lobittheme` pack (see [Pack layout](#pack-layout) and
[Limits](#limits)). A pilot-only pack does not appear on the Theme screen and does not change
the palette. Import it on the device under **Settings → Appearance → Pilot → Import pilot…**
(the picker accepts `.lobitpilot` and `.lobittheme` files; a theme pack with a `palette` and a
`pilot` imported there adds its theme to the Theme screen without applying it, and its pilot is
selected). On success the pilot is selected right away. Use **Remove pilot** on the same Pilot
screen to remove the pack from the device; if the pack also has a palette, its theme is removed
too, and if the pilot was selected the app switches back to Anna. Importing a pilot-only pack
from the Theme screen installs it without showing a new theme; its pilot still appears on the
Pilot screen.

### Pilot errors you may see

Import validation rejects a pack with an invalid pilot without installing anything; the Theme
screen shows the reason. Importing a pack without a `pilot` object from the Pilot screen shows
`This pack has no pilot.` and installs nothing. The pilot-specific messages are:

| Error | Cause |
|---|---|
| `This pack has no pilot.` | Imported from the Pilot screen a pack whose `theme.json` has no `pilot` object; nothing is installed. |
| `The theme pack's pilot is missing its base frame.` | The `pilot` object has no `frames.base` (or no `frames` object), or the base PNG is not in the archive. |
| `The theme pack is missing the pilot frame "<path>".` | A declared `blink` / `sing` / `glow` frame file is not in the archive. |
| `theme.json has an invalid pilot id.` | `pilot.id` is empty, longer than 40 characters, or contains anything other than `a`–`z`, `0`–`9`, `-`. |
| `The pilot id "<id>" is reserved for a built-in pilot.` | `pilot.id` is `anna`, `susie` or `none`. |
| `theme.json has an invalid pilot name (expected 1 to 24 characters).` | `pilot.name` is empty or longer than 24 characters. |
| `theme.json references an unsafe pilot frame path: <path>` | A `pilot.frames` path does not start with `pilot/`, does not end in `.png`, or contains `..`, `\`, a leading `/` or an empty component. |
| `theme.json has too many pilot sparkles (at most 8).` | `sparkles` has more than 8 points. |
| `theme.json has a pilot sparkle outside the frame.` | A sparkle is not an `[x, y]` integer pair inside `0…94` × `0…126`. |
| `The pilot frame "<path>" is not a valid PNG image.` | A file under `pilot/` is not a decodable PNG (or does not end in `.png`). |
| `The pilot frame "<path>" must be exactly 95×127 pixels.` | A pilot frame has the wrong dimensions. |
| `The pilot frame "<path>" has transparent pixels; frames must be fully opaque.` | A pilot frame has alpha below 255. |
| `The pilot frame "<path>" exceeds the 256 KB limit.` | A pilot frame is larger than 262,144 bytes. |

Missing or mistyped `pilot` fields (for example `pilot.id` or `pilot.name`) also produce the
general `theme.json is not valid: missing field <path>` / `invalid value at <path>` errors.

## Limits

| Limit | Value |
|---|---|
| `.lobittheme` archive size | 16 MiB (16,777,216 bytes) |
| Files in one archive | at most 256 entries |
| Total unpacked size | 32 MiB (33,554,432 bytes) |
| `theme.json` size | 128 KiB (131,072 bytes) |
| One font file | 8 MiB (8,388,608 bytes) |
| One image file | 1 MiB (1,048,576 bytes) |
| Image dimensions | 2048 × 2048 px max |
| Pilot frame dimensions | exactly 95 × 127 px |
| One pilot frame | 256 KiB (262,144 bytes) |
| Pilot frames used | up to 4 (`base`, `blink`, `sing`, `glow`) |
| Pilot `id` length | 1–40 characters (`a`–`z`, `0`–`9`, `-`) |
| Pilot `name` length | 1–24 characters |
| Pilot sparkles | 0–8 points inside the frame |
| Theme `id` length | 1–40 characters |
| Font `postScriptName` length | 1–128 characters |
| Entry path length | 512 UTF-8 bytes max |

## Zipping a pack

The ZIP must contain `theme.json` at its root. **Do not zip the folder itself**: an archive that
contains `ember-dusk/theme.json` instead of `theme.json` is rejected with
`The theme pack is missing theme.json.` A pilot-only pack is zipped the same way; rename the
result to `.lobitpilot`.

### Windows 11 (File Explorer)

1. Open the pack folder, for example `theme-packs\examples\ember-dusk\`.
2. Select the files **inside** it — for the example only `theme.json`; for a pack with extras
   also select the `fonts`, `images` and/or `pilot` folders (only the pilot frame PNGs that
   `theme.json` references, not `preview.png`). Do not select the `ember-dusk` folder itself.
3. Right-click the selection → **Send to** → **Compressed (zipped) folder**.
4. Windows creates `theme.json.zip` (or `<foldername>.zip`) next to the files. Rename it to
   `ember-dusk.lobittheme` (if you do not see the `.zip` extension, turn on **View → Show → File
   name extensions** first; confirm when Windows asks about changing the extension).
5. Optional check in Command Prompt (`cmd.exe`) from the folder:
   `tar -tf ember-dusk.lobittheme` must list `theme.json` at the top level, not
   `ember-dusk/theme.json` (a pack with a pilot lists `pilot/base.png` and the other frames it
   references).

On macOS or Linux, zip the **contents** of the folder from inside it, for example
`cd theme-packs/examples/ember-dusk && zip -r ../../ember-dusk.lobittheme . -x '.*'`, and rename
the result to `.lobittheme` if needed.

## Importing in the app

On iPhone/iPad:

1. Open **Settings → Appearance → Theme**.
2. Tap **Import theme pack…** (the `.lobittheme` button; the file picker opens in Files).
3. Pick the `.lobittheme` file, for example `ember-dusk.lobittheme`.

The pack is validated before anything is installed; on failure the Theme screen shows the
readable error message and nothing is changed. On success the pack is installed, appears under
"Installed", and becomes the active theme. Tap any installed theme to switch back to it later;
use **Remove pack** to delete an imported pack. The built-in themes cannot be
removed.

(The pixel Theme screen is part of the iOS settings UI; macOS keeps the legacy settings UI.)

## Validation errors you may see

| Error | Cause |
|---|---|
| `The theme pack is missing theme.json.` | `theme.json` is not at the root of the ZIP (often the folder was zipped). |
| `theme.json is missing the palette token "<token>".` | One of the ten palette keys is absent. |
| `theme.json has an invalid palette colour (expected #rrggbb).` | A palette value is not `#` + 6 hex digits. |
| `Theme pack format <n> is not supported (only format 1 is supported).` | `format` is not `1`. |
| `theme.json has an invalid theme id.` | `id` is empty, longer than 40 characters, or contains anything other than `a`–`z`, `0`–`9`, `-`. |
| `The theme id "<id>" is reserved for the built-in theme.` | `id` is the id of a built-in theme (`holographic-night`, `hero-pop`, `ember-dusk`, `sunset-shore`). |
| `theme.json references an unsafe font path: <path>` | `font.file` escapes `fonts/` or contains `..` / `\`. |
| `The theme pack is missing the font file <path>.` | `font.file` is not present in the archive. |
| `The font "<name>" could not be registered.` | CoreText rejected the font file (corrupt or unsupported). |
| `theme.json has an invalid value at <path>` / `missing field <path>` | Required field missing or wrong JSON type. |
| `The theme pack contains an unsafe file path: <path>` | Entry path uses `..`, an absolute path, backslashes or forbidden characters. |
| `The theme pack is not valid: unexpected file "<path>"` | The archive contains a file outside `theme.json`, `fonts/*.ttf|*.otf`, `images/*.png` and `pilot/*.png`. |
| `The image <path> exceeds the allowed size.` | Image file over 1 MiB or dimensions over 2048 px. |
| `theme.json has an invalid pilot id.` | `pilot.id` is empty, longer than 40 characters, or contains anything other than `a`–`z`, `0`–`9`, `-`. |
| `The pilot id "<id>" is reserved for a built-in pilot.` | `pilot.id` is `anna`, `susie` or `none`. |
| `theme.json has an invalid pilot name (expected 1 to 24 characters).` | `pilot.name` is empty or longer than 24 characters. |
| `theme.json references an unsafe pilot frame path: <path>` | A `pilot.frames` path does not start with `pilot/`, does not end in `.png`, or contains `..` / `\` / a leading `/`. |
| `The theme pack's pilot is missing its base frame.` | The `pilot` object has no `frames.base` or the base frame file is not in the archive. |
| `The theme pack is missing the pilot frame "<path>".` | A declared optional (`blink` / `sing` / `glow`) frame file is not in the archive. |
| `The pilot frame "<path>" is not a valid PNG image.` | A file under `pilot/` is not a decodable PNG (or is not `.png`). |
| `The pilot frame "<path>" must be exactly 95×127 pixels.` | A pilot frame has the wrong dimensions. |
| `The pilot frame "<path>" has transparent pixels; frames must be fully opaque.` | A pilot frame is not fully opaque. |
| `The pilot frame "<path>" exceeds the 256 KB limit.` | A pilot frame is over 256 KiB (262,144 bytes). |
| `theme.json has too many pilot sparkles (at most 8).` | More than 8 sparkle points. |
| `theme.json has a pilot sparkle outside the frame.` | A sparkle point is outside `0…94` × `0…126` or not an `[x, y]` pair. |
| `The theme pack is too large.` | Archive over 16 MiB. |

## Example pack: Ember Dusk

[`examples/ember-dusk/theme.json`](examples/ember-dusk/theme.json) is a complete format 1 pack
with no fonts or images (the built-in VT323 font is used). It is an original warm palette: deep
plum/charcoal backgrounds, amber and coral accents, cream text.

- `id`: `ember-dusk-example` (the same palette also ships built into the app as **Ember Dusk**, whose id `ember-dusk` is reserved)
- `name`: `Ember Dusk`
- `author`: `Lo-Bit`
- `version`: `1.0`

| Token | Hex | Role in this palette |
|---|---|---|
| `bg` | `#1a1218` | Deep plum/charcoal background |
| `bg2` | `#3d2835` | Lighter plum for empty bars, placeholders, pressed rows |
| `panel` | `#35222e` | Plum panel checker |
| `line` | `#6e4a5a` | Muted rose-plum borders and separators |
| `hi` | `#fff1d6` | Warm cream highlight |
| `accent` | `#ffb347` | Amber primary accent |
| `accent2` | `#ff7a6b` | Coral secondary accent |
| `text` | `#f5e6cf` | Cream primary text |
| `dim` | `#d9b08c` | Warm tan secondary text |
| `grid` | `#2e1e29` | Subtle dark plum grid lines |

### Contrast ratios

Computed with the WCAG 2.1 relative luminance formula (sRGB channels linearised, then
`(L1 + 0.05) / (L2 + 0.05)`). All text-carrying pairs are ≥ 4.5:1.

| Foreground | on `bg` | on `panel` | on `bg2` |
|---|---|---|---|
| `text` `#f5e6cf` | 14.95:1 | 12.05:1 | 11.01:1 |
| `dim` `#d9b08c` | 9.22:1 | 7.42:1 | 6.78:1 |
| `accent` `#ffb347` | 10.31:1 | 8.31:1 | 7.59:1 |
| `accent2` `#ff7a6b` | 7.21:1 | 5.81:1 | 5.31:1 |
| `hi` `#fff1d6` | 16.44:1 | 13.25:1 | 12.11:1 |

Button text:

| Foreground | on fill | Ratio |
|---|---|---|
| `bg` `#1a1218` | `accent` `#ffb347` (primary button) | 10.31:1 |
| `bg` `#1a1218` | `accent2` `#ff7a6b` (destructive fill) | 7.21:1 |

Decorative pairs (not text): `panel` on `bg` 1.24:1 (checker), `bg2` on `bg` 1.36:1, `line` on
`bg` 2.44:1, `line` on `panel` 1.97:1, `grid` on `bg` 1.17:1, `grid` on `panel` 1.06:1.

The same JSON is embedded in a test in `LoBitTests/ThemePackImporterTests.swift`, which builds an
in-memory `.lobittheme` archive with `theme.json` at its root and runs it through
`ThemePackImporter.validate(data:)` to check that the example keeps passing validation.
