# Lo-Bit theme packs

A theme pack is a ZIP archive with the extension `.lobittheme` that gives Lo-Bit its own palette
and, optionally, a pixel font (and future images). Format version 1 is implemented by
`ThemePackImporter` (`LoBit/Theme/Store/ThemePackImporter.swift`) and `ThemeManifest`
(`LoBit/Theme/Model/ThemeManifest.swift`).

Theme art and fonts must be **original** (or properly licensed): do not copy characters, logos,
symbols or colour schemes recognisable from existing games, anime, films, comics or brands.

A complete, ready-to-zip example lives in [`examples/ember-dusk/`](examples/ember-dusk/theme.json);
its palette and contrast ratios are listed [below](#example-pack-ember-dusk).

## Pack layout

```
theme.json            required, at the root of the archive
fonts/Name.ttf        optional, referenced by the theme.json "font" entry
images/anything.png   optional PNG files (reserved for future use, see below)
```

- `theme.json` must be at the **root** of the ZIP: `theme.json`, not `folder/theme.json`.
- Only these files are accepted: `theme.json`, `fonts/*.ttf` or `fonts/*.otf`, and
  `images/*.png`. Any other file rejects the pack with `unexpected file "<path>"`.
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
  the same `id` replaces the installed pack and applies it; a user-imported pack can be removed
  from the Theme screen (the built-in themes cannot).

## `theme.json` fields

`theme.json` must be UTF-8 JSON. Unknown extra keys are ignored by the decoder; do not rely on
them.

| Key | Type | Required | Rules |
|---|---|---|---|
| `format` | integer | yes | Must be `1`. Any other value fails with `Theme pack format <n> is not supported (only format 1 is supported).` |
| `id` | string | yes | 1–40 characters, only lowercase letters `a`–`z`, digits `0`–`9` and `-`. Used as the folder name under `Application Support/Lo-Bit/Themes/`. The ids of the built-in themes (`holographic-night`, `hero-pop`, `ember-dusk`) are reserved. Keep it stable across releases so re-importing replaces the old pack. |
| `name` | string | yes | Display name shown on the Theme screen. |
| `author` | string | yes | Author name; shown on the Theme screen under "Pack contents". |
| `version` | string | yes | Free-form version string (for example `"1.0"`); shown as `Imported pack · v<version>`. |
| `palette` | object | yes | Exactly the ten colour tokens below, all required, each a `#rrggbb` string. |
| `font` | object | no | `{ "file": "fonts/Name.ttf", "postScriptName": "Name-Regular" }`. Both fields are required when the object is present. See [Optional font](#optional-font). |

Missing top-level fields fail with `missing field <name>`. A missing palette token fails with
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
them, but the app does not render pack images yet; the format reserves `images/pilot.png` (pilot
portrait, mentioned on the Pilot screen) and `images/cover-frame.png` (cover frame). Any
`images/<name>.png` is accepted by the importer.

Rules checked on import:

- Only files under `images/` with the `.png` extension (case-insensitive) are allowed.
- Each file must be a real PNG: 8-byte PNG signature, first chunk is IHDR, width and height > 0.
- Each image file is at most **1 MiB** (1,048,576 bytes), and width and height are each at most
  **2048 px** (larger files fail with `The image <path> exceeds the allowed size.`).

Omit the folder if you do not need images: a pack with only `theme.json` is valid.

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
| Theme `id` length | 1–40 characters |
| Font `postScriptName` length | 1–128 characters |
| Entry path length | 512 UTF-8 bytes max |

## Zipping a pack

The ZIP must contain `theme.json` at its root. **Do not zip the folder itself**: an archive that
contains `ember-dusk/theme.json` instead of `theme.json` is rejected with
`The theme pack is missing theme.json.`

### Windows 11 (File Explorer)

1. Open the pack folder, for example `theme-packs\examples\ember-dusk\`.
2. Select the files **inside** it — for the example only `theme.json`; for a pack with extras
   also select the `fonts` and/or `images` folders. Do not select the `ember-dusk` folder itself.
3. Right-click the selection → **Send to** → **Compressed (zipped) folder**.
4. Windows creates `theme.json.zip` (or `<foldername>.zip`) next to the files. Rename it to
   `ember-dusk.lobittheme` (if you do not see the `.zip` extension, turn on **View → Show → File
   name extensions** first; confirm when Windows asks about changing the extension).
5. Optional check in Command Prompt (`cmd.exe`) from the folder:
   `tar -tf ember-dusk.lobittheme` must list `theme.json` at the top level, not
   `ember-dusk/theme.json`.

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
| `The theme id "<id>" is reserved for the built-in theme.` | `id` is the id of a built-in theme (`holographic-night`, `hero-pop`, `ember-dusk`). |
| `theme.json references an unsafe font path: <path>` | `font.file` escapes `fonts/` or contains `..` / `\`. |
| `The theme pack is missing the font file <path>.` | `font.file` is not present in the archive. |
| `The font "<name>" could not be registered.` | CoreText rejected the font file (corrupt or unsupported). |
| `theme.json has an invalid value at <path>` / `missing field <path>` | Required field missing or wrong JSON type. |
| `The theme pack contains an unsafe file path: <path>` | Entry path uses `..`, an absolute path, backslashes or forbidden characters. |
| `The theme pack is not valid: unexpected file "<path>"` | The archive contains a file outside `theme.json`, `fonts/*.ttf|*.otf`, `images/*.png`. |
| `The image <path> exceeds the allowed size.` | Image file over 1 MiB or dimensions over 2048 px. |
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
