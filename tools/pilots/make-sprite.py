#!/usr/bin/env python3
# Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
# Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
# Licensed under the Mozilla Public License 2.0.
# See LICENSE file in the project root for full license information.
"""Turn a character drawing into Lo-Bit pilot frames (95x127 PNGs).

Reads one character drawing (PNG/JPG/WebP/...), crops it to a portrait box,
optionally boosts saturation, resizes it with a box (area-average) filter to
95x127 and quantises it to at most 32 colours (MAXCOVERAGE + k-means, no
dither) -> base.png.  Optional options derive the animation frames from that
same 32-colour sprite:

  blink.png  --eyes (and --skin-sample)  closed eyes with a 1-px lash line
  sing.png   --jaw (recommended)          mouth opens wider: lower lip/tongue drop
             --mouth                      older mode: one dark row across the mouth
  glow.png   --glow (optional --glow-colors)  brightened accessory lights
  preview.png always written: every frame at 4x plus a zoomed face strip

Why tight crops look as sharp as Anna: Anna's sprite is natively 95x127 with
2-4 px outlines and big simple shapes.  Your drawing is usually 800-1200 px
tall; if the whole character fills the frame, each output pixel averages a lot
of detail, eyes shrink to 1-2 px and the blink/sing patches have nothing to
work with.  Cropping to a head-and-shoulders portrait lets every output pixel
show a bigger piece of the drawing, so outlines stay crisp and the eyes and
mouth stay several pixels wide - the same pixel density as Anna.

A source that is already 95x127 (for example the base.png of an existing pack)
is used as base.png as-is, so you can add or redo animation frames for a pilot
you already made without re-cropping the drawing.
"""

import argparse
import colorsys
import math
import os
import sys
from collections import Counter

try:
    from PIL import Image, ImageDraw, ImageFont
except ImportError:  # pragma: no cover - friendly message when Pillow is missing
    sys.stderr.write(
        "make-sprite: Pillow is required. Install it with: python -m pip install Pillow\n"
    )
    raise SystemExit(1)

# Frame geometry and limits from the .lobittheme pilot spec.
FRAME_W = 95
FRAME_H = 127
PALETTE_COLOURS = 32
MAX_FRAME_BYTES = 256 * 1024

# K-means iterations run after MAXCOVERAGE picks the 32-colour palette.
KMEANS_ITERATIONS = 4

# Skin / hair classification for the blink frame.  Distances are plain sRGB
# Euclidean distances (0..441).
SKIN_TOLERANCE = 48.0        # colours this close to the sampled skin count as skin
HAIR_RING_PADDING = 2        # px around an eye box where hair colours are read
HAIR_RING_MATCH = 20.0       # colour match to a non-skin colour around the box
EYE_COLOUR_MIN_SHARE = 0.03  # non-skin colours filling >= 3% of a box are "eye colours"
EYE_COLOUR_MIN_PIXELS = 3
HAIR_FAR_FROM_EYE = 50.0     # hair/other colours farther than this from eye colours are kept

# Glow frame: blend toward white, same amount as the built-in pilots.
GLOW_BLEND = 0.45

PREVIEW_SCALE = 4
MAX_STRIP_SCALE = 10
MAX_STRIP_HEIGHT = 380

EXAMPLES = """\
Examples (run from the repository root, Windows Command Prompt):

  python tools/pilots/make-sprite.py design-prototypes/_refs/susie-concept-03.png ^
      --out theme-packs/build/susie --crop 190,75,760,835 ^
      --eyes "21,34,47,58;43,56,44,53" --skin-sample 28,38,58,64 ^
      --mouth 36,44,69 --glow 62,86,30,66

  # base + blink only, default crop and default output folder
  python tools/pilots/make-sprite.py my-pilot.png --eyes "20,33,46,57;42,55,43,52"

  # custom accessory colours for the glow frame (hex colours from the palette)
  python tools/pilots/make-sprite.py my-pilot.png --glow 62,86,30,66 ^
      --glow-colors "#9a4fd0,#d07ae0"

Workflow: run the command, open preview.png, adjust --crop and the boxes until
the frames look right, then copy base.png / blink.png / sing.png / glow.png
(not preview.png) into your theme pack under pilot/ and reference them from
theme.json:

  "pilot": {
    "id": "my-pilot",
    "name": "My Pilot",
    "frames": {
      "base": "pilot/base.png",
      "blink": "pilot/blink.png",
      "sing": "pilot/sing.png",
      "glow": "pilot/glow.png"
    }
  }
"""


class SpriteError(Exception):
    """A user-facing error: bad option, invalid box or unreadable image."""


# MARK: - Small colour helpers


def rgb_distance(first, second):
    return math.sqrt(sum((a - b) ** 2 for a, b in zip(first, second)))


def relative_luminance(colour):
    """WCAG relative luminance of an sRGB 0..255 triple."""

    def linear(channel):
        value = channel / 255.0
        if value <= 0.04045:
            return value / 12.92
        return ((value + 0.055) / 1.055) ** 2.4

    r, g, b = colour
    return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)


def hue_saturation(colour):
    r, g, b = colour
    hue, saturation, _ = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
    return hue * 360.0, saturation


def blend_toward_white(colour, amount):
    return tuple(int(round(value + (255 - value) * amount)) for value in colour)


def darkest_palette_colour(palette):
    return min(palette, key=lambda c: (relative_luminance(c), sum(c), c))


def darkest_reddish_colour(palette):
    """Darkest warm red/orange palette colour, with red-dominant fallbacks."""
    candidates = []
    for colour in palette:
        hue, saturation = hue_saturation(colour)
        if (hue <= 30.0 or hue >= 330.0) and saturation >= 0.35:
            candidates.append(colour)
    if not candidates:
        candidates = [
            c for c in palette
            if c[0] > c[1] and c[0] > c[2] and hue_saturation(c)[1] >= 0.30
        ]
    if not candidates:
        candidates = [c for c in palette if c[0] > c[1] and c[0] > c[2]]
    if not candidates:
        return darkest_palette_colour(palette)
    return min(candidates, key=lambda c: (relative_luminance(c), sum(c), c))


def glow_family(colour):
    """Yellow or cyan/teal light colours, same families as make-pilot-data.js."""
    hue, saturation = hue_saturation(colour)
    if saturation >= 0.35 and 35.0 <= hue <= 65.0:
        return "yellow"
    if saturation >= 0.20 and 150.0 <= hue <= 200.0:
        return "teal"
    return None


# MARK: - Option parsing


def parse_ints(text, count, option):
    parts = [part.strip() for part in text.split(",")]
    if len(parts) != count:
        raise SpriteError(
            "%s expects %d comma-separated integers, got %r" % (option, count, text)
        )
    values = []
    for part in parts:
        try:
            values.append(int(part))
        except ValueError:
            raise SpriteError("%s contains a non-integer value: %r" % (option, part))
    return values


def parse_crop(text, width, height):
    x0, y0, x1, y1 = parse_ints(text, 4, "--crop")
    if not (0 <= x0 < x1 <= width and 0 <= y0 < y1 <= height):
        raise SpriteError(
            "--crop %d,%d,%d,%d is outside the %dx%d image or empty "
            "(expected x0 < x1, y0 < y1 inside the image)"
            % (x0, y0, x1, y1, width, height)
        )
    return (x0, y0, x1, y1)


def parse_eye_boxes(text):
    boxes = []
    for raw in text.split(";"):
        raw = raw.strip()
        if not raw:
            continue
        x0, x1, y0, y1 = parse_ints(raw, 4, "--eyes box")
        if not (0 <= x0 <= x1 < FRAME_W and 0 <= y0 <= y1 < FRAME_H):
            raise SpriteError(
                "--eyes box %r is outside the %dx%d sprite (expected x0,x1,y0,y1)"
                % (raw, FRAME_W, FRAME_H)
            )
        if x1 - x0 < 2:
            raise SpriteError(
                "--eyes box %r is too narrow for a lash line (need x1 - x0 >= 2)"
                % raw
            )
        if y1 - y0 < 2:
            raise SpriteError(
                "--eyes box %r is too short for a lash line (need y1 - y0 >= 2)"
                % raw
            )
        boxes.append((x0, x1, y0, y1))
    if not boxes:
        raise SpriteError("--eyes needs at least one box: x0,x1,y0,y1[;x0,x1,y0,y1...]")
    return boxes


def parse_skin_sample(text):
    x0, y0, x1, y1 = parse_ints(text, 4, "--skin-sample")
    if not (0 <= x0 <= x1 < FRAME_W and 0 <= y0 <= y1 < FRAME_H):
        raise SpriteError(
            "--skin-sample %r is outside the %dx%d sprite (expected x0,y0,x1,y1)"
            % (text, FRAME_W, FRAME_H)
        )
    return (x0, y0, x1, y1)


def parse_mouth(text):
    x0, x1, y = parse_ints(text, 3, "--mouth")
    if not (0 <= x0 <= x1 < FRAME_W and 0 <= y < FRAME_H):
        raise SpriteError(
            "--mouth %r is outside the %dx%d sprite (expected x0,x1,y)"
            % (text, FRAME_W, FRAME_H)
        )
    return (x0, x1, y)


def parse_jaw(text):
    parts = [part.strip() for part in text.split(",")]
    if len(parts) not in (4, 5):
        raise SpriteError("--jaw expects x0,x1,ysplit,y1 or x0,x1,ysplit,y1,drop, got %r" % text)
    try:
        values = [int(part) for part in parts]
    except ValueError:
        raise SpriteError("--jaw expects whole numbers, got %r" % text)
    x0, x1, ysplit, y1 = values[:4]
    drop = values[4] if len(values) == 5 else 2
    if not (0 <= x0 <= x1 < FRAME_W and 0 <= ysplit <= y1 < FRAME_H):
        raise SpriteError(
            "--jaw %r is outside the %dx%d sprite (expected x0,x1,ysplit,y1)" % (text, FRAME_W, FRAME_H)
        )
    if not 1 <= drop <= 4:
        raise SpriteError("--jaw drop must be 1 to 4 pixels, got %d" % drop)
    return (x0, x1, ysplit, y1, drop)


def parse_glow(text):
    x0, x1, y0, y1 = parse_ints(text, 4, "--glow")
    if not (0 <= x0 <= x1 < FRAME_W and 0 <= y0 <= y1 < FRAME_H):
        raise SpriteError(
            "--glow %r is outside the %dx%d sprite (expected x0,x1,y0,y1)"
            % (text, FRAME_W, FRAME_H)
        )
    return (x0, x1, y0, y1)


def parse_hex_colour(text):
    value = text.strip()
    if value.startswith("#"):
        value = value[1:]
    if len(value) != 6:
        raise SpriteError("--glow-colors expects #rrggbb values, got %r" % text)
    try:
        return tuple(int(value[i:i + 2], 16) for i in (0, 2, 4))
    except ValueError:
        raise SpriteError("--glow-colors expects #rrggbb values, got %r" % text)


def parse_glow_colours(text, palette):
    targets = []
    for raw in text.split(","):
        raw = raw.strip()
        if not raw:
            continue
        wanted = parse_hex_colour(raw)
        nearest = min(palette, key=lambda c: (rgb_distance(c, wanted), c))
        if rgb_distance(nearest, wanted) > 30.0:
            raise SpriteError(
                "--glow-colors colour %s is not close to any of the sprite's "
                "palette colours (closest: #%02x%02x%02x)"
                % (raw, nearest[0], nearest[1], nearest[2])
            )
        if nearest not in targets:
            targets.append(nearest)
    if not targets:
        raise SpriteError("--glow-colors needs at least one #rrggbb colour")
    return targets


# MARK: - Source image -> 32-colour base sprite


def load_source(path):
    if not os.path.isfile(path):
        raise SpriteError("input image not found: %s" % path)
    try:
        with Image.open(path) as opened:
            opened.load()
            image = opened.copy()
    except Exception as error:
        raise SpriteError("could not read input image %s: %s" % (path, error))

    has_alpha = image.mode in ("RGBA", "LA", "PA") or (
        image.mode == "P" and "transparency" in image.info
    )
    if has_alpha:
        rgba = image.convert("RGBA")
        width, height = rgba.size
        background = None
        for corner in ((0, 0), (width - 1, 0), (0, height - 1), (width - 1, height - 1)):
            pixel = rgba.getpixel(corner)
            if pixel[3] == 255:
                background = pixel[:3]
                break
        if background is None:
            background = (20, 20, 32)
        flattened = Image.new("RGB", rgba.size, background)
        flattened.paste(rgba, mask=rgba.split()[3])
        return flattened
    return image.convert("RGB")


def default_crop(width, height):
    """3:4 head-and-shoulders crop centred horizontally on the upper third."""
    crop_height = min(height, (width * 4) // 3)
    crop_width = max(1, (crop_height * 3) // 4)
    x0 = (width - crop_width) // 2
    y0 = height // 3 - crop_height // 2
    x0 = max(0, min(width - crop_width, x0))
    y0 = max(0, min(height - crop_height, y0))
    return (x0, y0, x0 + crop_width, y0 + crop_height)


def apply_saturation(image, factor):
    if abs(factor - 1.0) < 1e-9:
        return image
    hue, saturation, value = image.convert("HSV").split()
    table = [min(255, max(0, int(round(level * factor)))) for level in range(256)]
    saturation = saturation.point(table)
    return Image.merge("HSV", (hue, saturation, value)).convert("RGB")


def build_base(image, crop_box, saturation):
    if not math.isfinite(saturation) or saturation < 0:
        raise SpriteError("--saturation must be a number >= 0 (1.0 = unchanged)")
    cropped = image.crop(crop_box)
    cropped = apply_saturation(cropped, saturation)
    if cropped.width < FRAME_W or cropped.height < FRAME_H:
        sys.stderr.write(
            "make-sprite: note: crop is %dx%d, smaller than %dx%d; the frame will be "
            "upscaled and may look soft\n"
            % (cropped.width, cropped.height, FRAME_W, FRAME_H)
        )

    resampling = getattr(Image, "Resampling", Image)
    box_filter = getattr(resampling, "BOX", getattr(Image, "BOX", None))
    small = cropped.resize((FRAME_W, FRAME_H), box_filter)

    quantize_enum = getattr(Image, "Quantize", Image)
    method = getattr(quantize_enum, "MAXCOVERAGE", getattr(Image, "MAXCOVERAGE", None))
    dither_enum = getattr(Image, "Dither", Image)
    no_dither = getattr(dither_enum, "NONE", getattr(Image, "NONE", None))
    if method is None or no_dither is None:
        raise SpriteError("Pillow 9.1 or newer is required for MAXCOVERAGE quantisation")
    quantized = small.quantize(
        colors=PALETTE_COLOURS,
        method=method,
        kmeans=KMEANS_ITERATIONS,
        dither=no_dither,
    )
    base = quantized.convert("RGB")
    # Make sure the PNG is stored fully opaque RGB (no alpha channel at all).
    return base


def sprite_palette(image):
    counts = image.getcolors(maxcolors=FRAME_W * FRAME_H)
    frequencies = {colour: count for count, colour in counts}
    return sorted(frequencies, key=lambda colour: (-frequencies[colour], colour))


# MARK: - Animation frames


def sample_skin(base, skin_sample, eye_boxes):
    counts = Counter()
    if skin_sample is not None:
        x0, y0, x1, y1 = skin_sample
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                counts[base.getpixel((x, y))] += 1
    else:
        # No --skin-sample: the boxes surround the eyes with skin, so the most
        # common colour inside them is almost always the main skin tone.
        for x0, x1, y0, y1 in eye_boxes:
            for y in range(y0, y1 + 1):
                for x in range(x0, x1 + 1):
                    counts[base.getpixel((x, y))] += 1
    if not counts:
        raise SpriteError("could not sample a skin colour")
    return min(counts.items(), key=lambda item: (-item[1], item[0]))[0]


def make_blink(base, palette, eye_boxes, skin_base):
    out = base.copy()
    darkest = darkest_palette_colour(palette)

    for x0, x1, y0, y1 in eye_boxes:
        area = (x1 - x0 + 1) * (y1 - y0 + 1)

        # "Eye colours": non-skin palette colours that make up a real part of
        # the box (sclera, iris, pupil, lash outline).  Thin hair strands that
        # cross a box are minority colours.
        counts = Counter()
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                colour = base.getpixel((x, y))
                if rgb_distance(colour, skin_base) > SKIN_TOLERANCE:
                    counts[colour] += 1
        min_count = max(
            EYE_COLOUR_MIN_PIXELS, int(math.ceil(area * EYE_COLOUR_MIN_SHARE))
        )
        eye_colours = [colour for colour, n in counts.items() if n >= min_count]

        # Non-skin colours just outside the box: hair / other artwork that may
        # continue into the box.
        ring_colours = set()
        for y in range(max(0, y0 - HAIR_RING_PADDING), min(FRAME_H, y1 + HAIR_RING_PADDING + 1)):
            for x in range(max(0, x0 - HAIR_RING_PADDING), min(FRAME_W, x1 + HAIR_RING_PADDING + 1)):
                if x0 <= x <= x1 and y0 <= y <= y1:
                    continue
                colour = base.getpixel((x, y))
                if rgb_distance(colour, skin_base) > SKIN_TOLERANCE:
                    ring_colours.add(colour)

        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                colour = base.getpixel((x, y))
                if rgb_distance(colour, skin_base) <= SKIN_TOLERANCE:
                    continue  # already skin (or a close skin shade)
                # Hair/other is kept when it matches a colour around the box
                # and is far from the eye colours.
                keep_hair = (
                    any(rgb_distance(colour, ring) <= HAIR_RING_MATCH for ring in ring_colours)
                    and all(rgb_distance(colour, eye) > HAIR_FAR_FROM_EYE for eye in eye_colours)
                )
                if keep_hair:
                    continue
                out.putpixel((x, y), skin_base)

        # 1-px lash line across the lower-middle of the box, inset 1 px from
        # both sides, with the two ends raised 1 px.
        y_mid = y0 + ((y1 - y0) * 2) // 3
        for x in range(x0 + 1, x1):
            lash_y = y_mid - 1 if (x == x0 + 1 or x == x1 - 1) else y_mid
            out.putpixel((x, lash_y), darkest)
    return out


def make_sing(base, palette, mouth):
    x0, x1, y = mouth
    colour = darkest_reddish_colour(palette)
    out = base.copy()
    for x in range(x0, x1 + 1):
        out.putpixel((x, y), colour)
    return out, colour


def make_sing_jaw(base, palette, jaw):
    """Open the mouth wider: every non-skin pixel of the lower mouth (rows ysplit..y1 in the
    box: lower lip, tongue) moves down by `drop` rows, and the gap it leaves becomes the
    mouth interior (the darkest red-ish palette colour). Skin is the most common colour in
    the box. Nothing is drawn over the upper lip or teeth."""
    x0, x1, ysplit, y1, drop = jaw
    counts = {}
    for y in range(ysplit - 3 if ysplit >= 3 else 0, y1 + 1):
        for x in range(x0, x1 + 1):
            colour = base.getpixel((x, y))
            counts[colour] = counts.get(colour, 0) + 1
    skin = max(counts, key=counts.get)
    # Prefer the darkest red already used around the mouth (lip shadow, inner mouth).
    mouth_colours = [c for c in counts if rgb_distance(c, skin) > 24]
    interior = darkest_reddish_colour(mouth_colours) if mouth_colours else darkest_reddish_colour(palette)
    lower = [(x, y) for y in range(ysplit, y1 + 1) for x in range(x0, x1 + 1)
             if rgb_distance(base.getpixel((x, y)), skin) > 24]
    if not lower:
        raise SpriteError("--jaw found no mouth pixels below row %d in the box (only skin)" % ysplit)
    moved = {}
    for (x, y) in lower:
        if y + drop < FRAME_H:
            moved[(x, y + drop)] = base.getpixel((x, y))
    for (x, y) in lower:
        for step in range(drop):
            if (x, y + step) not in moved:
                moved[(x, y + step)] = interior
    out = base.copy()
    for (x, y), colour in moved.items():
        out.putpixel((x, y), colour)
    return out, interior


def make_glow(base, palette, glow_box, glow_colours):
    """Brighten the lit accessory pixels inside the box 45% toward white."""
    x0, x1, y0, y1 = glow_box
    note = None
    if glow_colours is not None:
        targets = parse_glow_colours(glow_colours, palette)
        target_set = set(targets)
    else:
        present = set()
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                present.add(base.getpixel((x, y)))
        target_set = {colour for colour in present if glow_family(colour)}
        if not target_set:
            # No yellow/teal lights in the box: fall back to the literal rule
            # and brighten everything inside the box.
            target_set = None
            note = (
                "no yellow or teal light colours found in the glow box; "
                "brightening every pixel inside the box (use --glow-colors to pick accessory colours)"
            )

    out = base.copy()
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            colour = base.getpixel((x, y))
            if target_set is not None and colour not in target_set:
                continue
            out.putpixel((x, y), blend_toward_white(colour, GLOW_BLEND))
    return out, target_set, note


# MARK: - Output and preview


def save_frame(image, path):
    if image.size != (FRAME_W, FRAME_H):
        raise SpriteError("internal error: frame %s is not %dx%d" % (path, FRAME_W, FRAME_H))
    opaque = image.convert("RGB")
    opaque.save(path, format="PNG", optimize=True)
    size = os.path.getsize(path)
    if size > MAX_FRAME_BYTES:
        raise SpriteError(
            "frame %s is %d bytes, over the 256 KB pilot frame limit" % (path, size)
        )
    return size


def load_font(size):
    try:
        return ImageFont.load_default(size=size)
    except TypeError:
        return ImageFont.load_default()


def preview_face_box(eye_boxes, mouth, glow_box):
    x0, y0, x1, y1 = FRAME_W, FRAME_H, 0, 0
    found = False

    def include(ax0, ay0, ax1, ay1):
        nonlocal x0, y0, x1, y1, found
        x0 = min(x0, ax0)
        y0 = min(y0, ay0)
        x1 = max(x1, ax1)
        y1 = max(y1, ay1)
        found = True

    # The face strip zooms the eyes and mouth so blink/sing differences are
    # easy to check; only when neither is given does the glow box stand in.
    if eye_boxes:
        for bx0, bx1, by0, by1 in eye_boxes:
            include(bx0, by0, bx1, by1)
    if mouth is not None:
        mx0, mx1, my = mouth
        include(mx0, my, mx1, my)
    if not found and glow_box is not None:
        gx0, gx1, gy0, gy1 = glow_box
        include(gx0, gy0, gx1, gy1)
    if not found:
        return (12, 14, 82, 78)
    pad = 3
    return (
        max(0, x0 - pad),
        max(0, y0 - pad),
        min(FRAME_W - 1, x1 + pad),
        min(FRAME_H - 1, y1 + pad),
    )


def draw_centered(draw, center_x, y, text, font, fill):
    width = draw.textlength(text, font=font)
    draw.text((center_x - width / 2, y), text, fill=fill, font=font)


def write_preview(path, frames, face_box):
    margin = 16
    gap = 16
    label_height = 24
    caption_height = 26
    background = (16, 16, 24)
    border = (74, 74, 96)
    label_colour = (226, 226, 238)
    caption_colour = (150, 160, 190)

    frame_w = FRAME_W * PREVIEW_SCALE
    frame_h = FRAME_H * PREVIEW_SCALE
    count = len(frames)

    # Frames row width.
    frames_row_w = count * frame_w + (count - 1) * gap

    # Face strip: crop the union of the provided boxes and zoom it as far as
    # it fits in the same content width.
    fx0, fy0, fx1, fy1 = face_box
    crop_w = fx1 - fx0 + 1
    crop_h = fy1 - fy0 + 1
    if count:
        max_strip_w = max(frames_row_w, 4 * frame_w)
    else:
        max_strip_w = 4 * frame_w
    strips = [image.crop((fx0, fy0, fx1 + 1, fy1 + 1)) for _, image in frames]
    zoom = max(1, min(MAX_STRIP_SCALE, max_strip_w // max(1, count * crop_w)))
    zoom = min(zoom, max(1, MAX_STRIP_HEIGHT // max(1, crop_h)))
    strip_w = crop_w * zoom
    strip_h = crop_h * zoom
    strip_row_w = count * strip_w + (count - 1) * gap

    content_w = max(frames_row_w, strip_row_w)
    width = content_w + margin * 2
    frames_y = margin + caption_height
    strip_caption_y = frames_y + frame_h + label_height + margin
    strip_y = strip_caption_y + caption_height
    height = strip_y + strip_h + label_height + margin

    canvas = Image.new("RGB", (width, height), background)
    draw = ImageDraw.Draw(canvas)
    label_font = load_font(16)
    caption_font = load_font(14)

    draw.text((margin, margin), "Frames (x%d, nearest-neighbour)" % PREVIEW_SCALE,
              fill=caption_colour, font=caption_font)
    resampling = getattr(Image, "Resampling", Image)
    nearest = getattr(resampling, "NEAREST", Image.NEAREST)
    x = margin + max(0, (content_w - frames_row_w) // 2)
    for name, image in frames:
        scaled = image.resize((frame_w, frame_h), nearest)
        draw.rectangle(
            (x - 2, frames_y - 2, x + frame_w + 1, frames_y + frame_h + 1),
            outline=border,
        )
        canvas.paste(scaled, (x, frames_y))
        label = name + ".png"
        draw_centered(
            draw,
            x + frame_w // 2,
            frames_y + frame_h + 3,
            label,
            label_font,
            label_colour,
        )
        x += frame_w + gap

    draw.text(
        (margin, strip_caption_y),
        "Face strip (x%d): boxes x%d..%d, y%d..%d" % (zoom, fx0, fx1, fy0, fy1),
        fill=caption_colour,
        font=caption_font,
    )
    x = margin + max(0, (content_w - strip_row_w) // 2)
    y = strip_y
    for (name, _), strip in zip(frames, strips):
        zoomed = strip.resize((strip_w, strip_h), nearest)
        draw.rectangle((x - 2, y - 2, x + strip_w + 1, y + strip_h + 1), outline=border)
        canvas.paste(zoomed, (x, y))
        draw_centered(
            draw,
            x + strip_w // 2,
            y + strip_h + 3,
            name + ".png",
            label_font,
            label_colour,
        )
        x += strip_w + gap

    canvas.save(path, format="PNG", optimize=True)


# MARK: - Main


def run(args):
    image = load_source(args.image)
    width, height = image.size

    if args.crop is not None:
        crop_box = parse_crop(args.crop, width, height)
    else:
        crop_box = default_crop(width, height)

    eye_boxes = parse_eye_boxes(args.eyes) if args.eyes is not None else None
    skin_sample = parse_skin_sample(args.skin_sample) if args.skin_sample is not None else None
    mouth = parse_mouth(args.mouth) if args.mouth is not None else None
    jaw = parse_jaw(args.jaw) if args.jaw is not None else None
    if mouth is not None and jaw is not None:
        raise SpriteError("use either --jaw or --mouth, not both")
    glow_box = parse_glow(args.glow) if args.glow is not None else None
    if args.glow_colors is not None and glow_box is None:
        raise SpriteError("--glow-colors needs --glow x0,x1,y0,y1")

    if image.size == (FRAME_W, FRAME_H) and args.crop is None:
        # Already a sprite (e.g. an existing pack's base.png): keep it exactly.
        base = image.convert("RGB")
    else:
        base = build_base(image, crop_box, args.saturation)
    palette = sprite_palette(base)

    frames = [("base", base)]
    if eye_boxes is not None:
        skin_base = sample_skin(base, skin_sample, eye_boxes)
        blink = make_blink(base, palette, eye_boxes, skin_base)
        frames.append(("blink", blink))
    if mouth is not None:
        sing, mouth_colour = make_sing(base, palette, mouth)
        frames.append(("sing", sing))
    if jaw is not None:
        sing, mouth_colour = make_sing_jaw(base, palette, jaw)
        frames.append(("sing", sing))
    if glow_box is not None:
        glow, glow_targets, glow_note = make_glow(base, palette, glow_box, args.glow_colors)
        frames.append(("glow", glow))
        if glow_note:
            sys.stderr.write("make-sprite: note: %s\n" % glow_note)

    out_dir = args.out
    try:
        os.makedirs(out_dir, exist_ok=True)
    except OSError as error:
        raise SpriteError("could not create output folder %s: %s" % (out_dir, error))

    written = []
    for name, frame in frames:
        size = save_frame(frame, os.path.join(out_dir, name + ".png"))
        written.append((name, size))
    preview_path = os.path.join(out_dir, "preview.png")
    face_boxes = list(eye_boxes or [])
    if jaw is not None:
        face_boxes.append((jaw[0], jaw[1], max(0, jaw[2] - 3), min(FRAME_H - 1, jaw[3] + jaw[4])))
    write_preview(preview_path, frames, preview_face_box(face_boxes or None, mouth, glow_box))

    # Mention stale frames from a previous run with different options.
    produced = {name for name, _ in frames}
    for stale in ("base", "blink", "sing", "glow"):
        if stale not in produced and os.path.isfile(os.path.join(out_dir, stale + ".png")):
            sys.stderr.write(
                "make-sprite: note: %s exists from an earlier run but was not regenerated\n"
                % os.path.join(out_dir, stale + ".png")
            )

    crop_text = "%d,%d,%d,%d" % crop_box
    print("Source: %dx%d, crop %s -> %dx%d, %d colours"
          % (width, height, crop_text, FRAME_W, FRAME_H, len(palette)))
    for name, size in written:
        print("  %-12s %d bytes" % (name + ".png", size))
    print("  %-12s %d bytes" % ("preview.png", os.path.getsize(preview_path)))
    if eye_boxes is not None:
        print("Blink skin: #%02x%02x%02x" % skin_base)
    if mouth is not None or jaw is not None:
        print("Sing mouth colour: #%02x%02x%02x" % mouth_colour)
    if glow_box is not None:
        if glow_targets is None:
            print("Glow: every pixel in the box")
        else:
            print("Glow colours: %s" % ", ".join(
                "#%02x%02x%02x" % colour for colour in sorted(glow_targets)
            ))
    if len(frames) == 1:
        print("Only base.png was generated (add --eyes, --mouth and/or --glow for animation frames).")
    print("Output folder: %s" % out_dir)
    return 0


def build_parser():
    parser = argparse.ArgumentParser(
        prog="make-sprite.py",
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=EXAMPLES,
    )
    parser.add_argument("image", help="source drawing (PNG, JPG, WebP, ...).")
    parser.add_argument(
        "--out",
        default=os.path.join("theme-packs", "build", "pilot"),
        metavar="DIR",
        help="output folder for base/blink/sing/glow/preview PNGs "
             "(default: theme-packs/build/pilot; the folder is gitignored).",
    )
    parser.add_argument(
        "--crop",
        metavar="x0,y0,x1,y1",
        help="source-image crop box in pixels (x1/y1 exclusive), e.g. 190,75,760,835. "
             "Default: a 3:4 head-and-shoulders box centred on the upper third of the image.",
    )
    parser.add_argument(
        "--saturation",
        type=float,
        default=1.0,
        metavar="FACTOR",
        help="saturation multiplier applied after cropping (1.0 = unchanged, 1.25 = +25%%, "
             "0 = greyscale). Default: 1.0.",
    )
    parser.add_argument(
        "--eyes",
        metavar="x0,x1,y0,y1;...",
        help="one or more inclusive eye boxes in 95x127 sprite pixels, separated by ';', "
             "e.g. \"21,34,47,58;43,56,44,53\". Enables blink.png (skin fill + 1-px lash line).",
    )
    parser.add_argument(
        "--skin-sample",
        metavar="x0,y0,x1,y1",
        help="inclusive sprite-pixel box containing plain skin (e.g. the cheek); its most "
             "common colour is the skin tone used to erase the eyes. Default when --eyes "
             "is given: the most common colour inside the eye boxes themselves.",
    )
    parser.add_argument(
        "--mouth",
        metavar="x0,x1,y",
        help="inclusive mouth columns x0..x1 and row y in sprite pixels, e.g. 36,44,69 "
             "(the row sits one pixel below the mouth line). Enables sing.png: paints that "
             "row with the darkest red-ish palette colour.",
    )
    parser.add_argument(
        "--jaw",
        metavar="x0,x1,ysplit,y1[,drop]",
        help="box around the mouth in sprite pixels, split at the row where the lower lip / "
             "tongue starts, e.g. 33,47,68,74. Enables sing.png: the lower part of the mouth "
             "drops by drop rows (default 2) and the gap becomes the dark mouth interior, so "
             "the mouth opens wider instead of showing a dark line. Replaces --mouth.",
    )
    parser.add_argument(
        "--glow",
        metavar="x0,x1,y0,y1",
        help="inclusive sprite-pixel box around the accessory that should light up, "
             "e.g. 62,86,30,66. Enables glow.png: brightens lit colours in the box 45%% "
             "toward white.",
    )
    parser.add_argument(
        "--glow-colors",
        metavar="#rrggbb,...",
        help="comma-separated hex colours to brighten for glow.png instead of the default "
             "yellow and cyan/teal light colours, e.g. \"#9a4fd0,#d07ae0\" (each is matched "
             "to the nearest of the 32 sprite palette colours). Needs --glow.",
    )
    return parser


def main(argv=None):
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        return run(args)
    except SpriteError as error:
        sys.stderr.write("make-sprite: error: %s\n" % error)
        return 2


if __name__ == "__main__":
    sys.exit(main())
