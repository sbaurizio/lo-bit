# Lo-Bit theme system

This document describes how Lo-Bit's pixel-art skin is built in SwiftUI. It follows the approved
HTML prototypes in `design-prototypes/` (style C "hybrid", theme "Holographic Night").

## Goals

- One place for every visual token: palette, pixel font, pixel unit, icon set, images.
- Reusable pixel components, so screens are re-skinned by composition, not by copying styles.
- User-imported **theme packs** (palette, images, fonts) without code changes.
- Accessibility: a "readable font" switch (system font instead of the pixel font) and a
  "reduce motion" switch that also follows the system setting.
- Works on iOS and macOS (the app builds for both), with no dependency on the rest of the app.

## Layout

All theme code lives in `LoBit/Theme/` (the folder is synchronized with the Xcode project, so new
files need no project edits). Theme code imports only SwiftUI, CoreGraphics, CoreText and
Foundation. It never imports app types (services, models, view models).

```
LoBit/Theme/
  Model/        PixelPalette, PixelTheme, ThemeManifest (pack format), built-in themes
  Store/        ThemeStore (current theme + accessibility switches, persisted)
  Typography/   PixelFont (font registration and Font helpers)
  Components/   PixelPanel, PixelBrackets, PixelIcon, PixelSegmentBar, PixelButtonStyle,
                PixelToggleStyle, StepEqualizer, ScanlineOverlay, PixelGrid, PixelatedImage
  Icons/        PixelIcons (16x16 glyphs as string grids, same data as the prototypes)
  Fonts/        bundled pixel font (.ttf) and its license
  Preview/      ThemeGalleryView (every component on one screen, for checking on device)
```

## Tokens

`PixelPalette` holds the ten tokens used by the prototypes, as hex strings in packs and as
`Color` in code:

| Token | Holographic Night | Role |
|---|---|---|
| `bg` | `#080b20` | screen background |
| `bg2` | `#1a2463` | empty segments, pressed rows |
| `panel` | `#1a2463` | checkered panel fill |
| `line` | `#3348b8` | borders, separators |
| `hi` | `#e6fbff` | highlights, button bevel |
| `accent` | `#3fd9ff` | primary accent (cyan) |
| `accent2` | `#ff5ac0` | secondary accent (magenta) |
| `text` | `#e6fbff` | primary text |
| `dim` | `#3fd9ff` | secondary text |
| `grid` | `#121a4a` | background grid, row separators |

Other tokens:

- **Pixel unit** `px = 2` points: border width, segment gaps, clipped corners.
- **Pixel font**: VT323 (SIL Open Font License), sizes 36 / 24 / 20 for title / body / label.
  With "readable font" on, the system font at 22 / 16 / 13.
- **Icons**: 16x16 grids drawn at integer scales (16, 32, 48 points), no anti-aliasing.

## Store and environment

`ThemeStore` is an `@Observable`, main-actor class created once in `LoBitApp` and injected with
`.environment(themeStore)`. It exposes the current `PixelTheme`, `readableFont`,
`reduceMotion` (true when the user switch or the system setting is on) and the list of
installed themes. The user switches and the selected theme id are persisted in
`UserDefaults`. Views read it with `@Environment(ThemeStore.self)`.

## Components

Each component reads the palette from `ThemeStore`, so a theme change recolors everything.

- `PixelPanel`: checkered 2x2 fill (`bg` + `panel`), 2-point `line` border, clipped corners.
- `PixelBrackets`: corner brackets in `accent`, used on hero panels.
- `PixelIcon(name:size:)`: draws a 16x16 grid with `Canvas`, one rectangle per filled run.
- `PixelSegmentBar(value:segments:)`: seek and volume bars made of segments, head in `accent2`.
- `PixelButtonStyle`: chunky clipped-corner button with a bevel, pressed state moves 2 points.
- `PixelToggleStyle`: square switch, filled `accent` when on.
- `StepEqualizer`: bars that change height in steps (no smooth animation); static with reduce motion.
- `ScanlineOverlay`: horizontal lines every 4 points plus a slow stepped sweep (no sweep with reduce motion).
- `PixelGrid`: the background grid.
- `PixelatedImage`: downsamples an image to 48x48, quantizes it to the theme palette with a
  4x4 Bayer dither, and shows it with `.interpolation(.none)`. The result is cached per image
  and theme.

## Theme packs

A pack is a `.zip` (extension `.lobittheme`) with:

```
theme.json        { "format": 1, "id": "...", "name": "...", "author": "...", "version": "...",
                    "palette": { "bg": "#rrggbb", ... all ten tokens ... },
                    "font": { "file": "fonts/Name.ttf", "postScriptName": "Name-Regular" } }
fonts/            optional .ttf/.otf files
images/           optional PNGs: pilot.png, cover-frame.png
```

Rules checked on import: valid JSON with `format` 1, all ten palette tokens present and valid,
files only inside the pack folder, fonts that register with CoreText, images within size limits.
Invalid packs are rejected with a readable error. Installed packs are copied to Application
Support. Packs must use original art; the built-in theme cannot be removed.

Pack import is implemented after the built-in theme is in place; the model and the decoder come
first so the format is fixed early.

## Rollout

1. Theme foundation: model, store, font, icons, components, gallery screen (reachable from
   Settings so it can be checked on device).
2. Player re-skin: the existing player keeps its logic; its background, cover, scrubber,
   controls, volume and bottom bar are replaced with pixel components, and the pilot panel
   with Anna is added.
3. Home and library, album detail, queue, settings, following prototypes 03 to 06.
4. Theme pack import.
