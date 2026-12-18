# Creating themes and pilots

Lo-Bit separates two appearance choices:

- the **style**: a palette and optional pixel font from a `.lobittheme` theme pack;
- the **pilot**: the pixel-art character portrait shown in the player and mini player.

A user imports a theme pack on the device (no code changes). One pack can bring a style, a
pilot, or both. This page is the entry point for people and AI agents who want to create one.

## Read these first

- **[Theme pack authoring guide](../../theme-packs/README.md)** (`theme-packs/README.md`): the
  full format 1 reference — pack layout, every `theme.json` field, the ten palette tokens and
  which UI parts they colour, contrast rules, optional fonts, limits, zipping, importing and
  all validation errors.
  - **[Pilots](../../theme-packs/README.md#pilots)** (`#pilots`): what a pilot is, the pilot
    object and frame rules, how to prepare a drawing (prompt tips), the tool workflow with the
    Susie example command, how to find the eye/mouth/glow boxes, packing and pilot errors.
    - [Preparing a pilot drawing](../../theme-packs/README.md#preparing-a-pilot-drawing)
    - [Making pilot frames with the tool](../../theme-packs/README.md#making-pilot-frames-with-the-tool)
    - [Packing and importing a pilot](../../theme-packs/README.md#packing-and-importing-a-pilot)
- **[Example pack: Ember Dusk](../../theme-packs/examples/ember-dusk/theme.json)**
  (`theme-packs/examples/ember-dusk/`): a complete, valid format 1 `theme.json` with an original
  palette; its palette table and contrast ratios are in
  [Example pack: Ember Dusk](../../theme-packs/README.md#example-pack-ember-dusk). Start a style
  pack from it; add a `pilot/` folder and a `"pilot"` block the same way as any other pack.
- **[Pilot sprite tool](../../tools/pilots/make-sprite.py)** (`tools/pilots/make-sprite.py`,
  Python 3 + Pillow): turns one character drawing into valid 95 × 127 `base.png`, optional
  `blink.png` / `sing.png` / `glow.png` frames, and `preview.png`. Run
  `python tools/pilots/make-sprite.py --help` for every option and the Susie example. Write
  output to `theme-packs/build/` (gitignored) or a scratch folder — never commit generated
  frames.
- **[Theme system in Swift](../theme-system.md)** (`docs/theme-system.md`) and
  **[Handoff](../HANDOFF.md)** (`docs/HANDOFF.md`): how the pixel skin is built, current state and
  compile pitfalls. For maintainers only, `tools/pilots/make-pilot-data.js` turns the approved
  prototype sprite JSON into the generated built-in pilot data Swift file.

## Rules in one place

- **Original characters and art only.** No characters, logos, symbols, names or text from
  existing games, anime, films, comics or brands. Colour palettes may take inspiration from
  anywhere (colours are not IP) as long as nothing else in the pack refers to the source work.
  Do not name a pilot after an existing character, and do not trace or lightly edit an existing
  sprite.
- **Pilot frames** must be PNG, exactly **95 × 127** pixels, **fully opaque**, at most **256 KiB**
  each, stored inside the pack at a safe relative path that starts with `pilot/` and ends in
  `.png` (for example `pilot/base.png`). `frames.base` is required; `blink`, `sing`, `glow` are
  optional. Frames are shown **as-is** with nearest-neighbour scaling — there is no palette
  step — so export final pixels.
- **Pilot identity**: `pilot.id` is 1–40 characters of `a`–`z`, `0`–`9`, `-` and cannot be
  `anna`, `susie` or `none`; `pilot.name` is 1–24 characters. In the app the id becomes
  `pack:<themeId>:<pilotId>`. Optional `sparkles`: 0–8 integer `[x, y]` points inside the frame
  (`0 ≤ x ≤ 94`, `0 ≤ y ≤ 126`).
- **Theme identity**: `theme.id` is 1–40 characters of `a`–`z`, `0`–`9`, `-`; `holographic-night`,
  `hero-pop` and `ember-dusk` are reserved for the built-in themes. Palette values are
  `#rrggbb` and the contrast pairs in the README must stay ≥ 4.5:1.
- **Packing**: the `.lobittheme` ZIP must contain `theme.json` at its root. Only `theme.json`,
  `fonts/*.ttf|*.otf`, `images/*.png` and `pilot/*.png` frames are accepted. Leave `preview.png`,
  source drawings and scratch files out of the archive.
- **No app changes**: user packs are data-only; an invalid pack is rejected on import with a
  readable message and nothing is installed or changed.

## Quick workflow

1. Create a pack folder with an original palette `theme.json` (start from
   `theme-packs/examples/ember-dusk/theme.json`; see the README for fields and contrast).
2. For a pilot, draw an original character (head-and-shoulders or waist-up, 3/4 view, plain
   dark background, bold outlines, big simple shapes; pixel-art-style sources are crispest) and
   run `tools/pilots/make-sprite.py` with `--out theme-packs/build/<name>`. Open `preview.png`
   and adjust `--crop`, `--eyes`, `--skin-sample`, `--mouth`, `--glow` until the frames look
   right (details and the Susie example command: README → Pilots).
3. Copy only the frames you need (`base.png` and optionally `blink.png`, `sing.png`, `glow.png`
   — not `preview.png`) into `<pack>/pilot/` and add the `"pilot"` object to `theme.json`
   referencing `pilot/base.png`, etc.
4. Zip the **contents** of the pack folder (not the folder itself), rename to
   `<name>.lobittheme`, and check with `tar -tf <name>.lobittheme` that it lists `theme.json` at
   the top (plus `pilot/base.png` and the other frames). See
   [Zipping a pack](../../theme-packs/README.md#zipping-a-pack) and
   [Importing in the app](../../theme-packs/README.md#importing-in-the-app).
5. On iPhone/iPad: **Settings → Appearance → Theme → Import theme pack…**; then choose the pilot
   under **Settings → Appearance → Pilot** (it sits next to Anna and Susie while the pack is
   installed; removing the pack switches a selected pack pilot back to Anna).

## What not to do

- **Do not edit Anna's or Susie's data files by hand**: `LoBit/Theme/Pilot/AnnaPilotData.swift`
  and `LoBit/Theme/Pilot/SusiePilotData.swift` say `GENERATED — do not edit by hand`. Change the
  approved prototype / source sprite and regenerate through the maintainer's pipeline (for
  example `tools/pilots/make-pilot-data.js` turns the sprite JSON into the data file), or leave
  it to the maintainer.
- **Do not add built-in themes or pilots through a pack or by editing Swift for a pack.**
  Built-in themes and pilots are added by the maintainer (concept art, generated data, catalog,
  store, screens and tests). Packs are data-only `.lobittheme` archives. Built-in ids (`anna`,
  `susie`, `none`; `holographic-night`, `hero-pop`, `ember-dusk`) are reserved.
- **Do not use existing IP**: no copied, traced or lightly edited characters, logos, symbols,
  names or text from games, anime, films, comics or brands; colours alone are fine. Do not
  prompt for a named existing character.
- **Do not commit generated images or scratch output**: frames, previews and test packs belong
  in `theme-packs/build/` (gitignored) or a temp folder. Do not publish or commit
  `design-prototypes/_refs/` concept art (local reference, gitignored) and do not put it inside
  a pack.
- **Do not put extra files in the ZIP**: no `preview.png`, `__MACOSX`, `.DS_Store`, source
  drawings or a nested `<folder>/theme.json`. Run the tool into a fresh `--out` folder so stale
  `blink.png`/`sing.png`/`glow.png` files are not packed by accident.
- **Do not ship invalid frames**: no transparency/alpha, no non-PNG files, not other sizes than
  95 × 127, not over 256 KiB, and never more than 8 sparkles or points outside the frame.
- **Do not edit app Swift files or `LoBit/Localizable.xcstrings` when authoring a pack.** If you
  are changing app code (for example built-in themes/pilots), follow `CLAUDE.md`,
  `CONTRIBUTING.md` and the compile pitfalls in `docs/HANDOFF.md`, touch only the files your
  task lists, and leave choices to the maintainer.
- **Do not rely on undocumented keys or future formats**: `format` must be `1`; unknown keys are
  ignored and other formats are rejected.
