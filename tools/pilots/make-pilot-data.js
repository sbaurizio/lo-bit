#!/usr/bin/env node
// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.
//
// make-pilot-data.js — turns a pilot sprite JSON ({ palette, rows, blink, sing })
// into a Swift data file shaped like LoBit/Theme/Pilot/AnnaPilotData.swift.
// Plain Node, no dependencies.
//
// Usage (from the repository root):
//   node tools/pilots/make-pilot-data.js susie
//   node tools/pilots/make-pilot-data.js <sprite.json> <OutputPilotData.swift> [options]
//
// Generic options:
//   --enum <Name>              Swift enum name (default: output file name without .swift)
//   --source <path>            Path shown in the "GENERATED from ..." header (default: input path)
//   --credit <text>            Character credit comment line
//   --glow <minX,maxX,minY,maxY>  Inclusive glow box in sprite pixel coordinates
//   --glow-blend <0..1>        Blend toward #ffffff for glow colours (default: 0.45)
//   --glow-colors <i,j,...>    Palette indices to map; default: yellow + teal/cyan colours in the box
//   --sparkles <x,y;x,y;...>   Sparkle centres; each must sit on the background colour
//   --background <index>       Background palette index (default: detected from pixel 0,0)
//
// Presets:
//   susie                      design-prototypes/15-susie/susie-sprite.json -> SusiePilotData.swift
//                              (glow box x 62–86, y 30–66; five sparkles around her head)
"use strict";

const fs = require("fs");
const path = require("path");

const REPO_ROOT = path.resolve(__dirname, "..", "..");
const ALPHABET = "0123456789abcdefghijklmnopqrstuv";

const LICENSE_HEADER = [
  "// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers",
  "// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette",
  "// Licensed under the Mozilla Public License 2.0.",
  "// See LICENSE file in the project root for full license information.",
  ""
];

const PRESETS = {
  susie: {
    input: "design-prototypes/15-susie/susie-sprite.json",
    output: "LoBit/Theme/Pilot/SusiePilotData.swift",
    enumName: "SusiePilotData",
    source: "design-prototypes/15-susie/susie-sprite.json",
    credit: "Susie is an original character by the Lo-Bit maintainer.",
    glow: { minX: 62, maxX: 86, minY: 30, maxY: 66, blend: 0.45 },
    sparkles: [
      [10, 10],
      [86, 12],
      [6, 46],
      [90, 36],
      [86, 68]
    ]
  }
};

function fail(message) {
  console.error("make-pilot-data: " + message);
  process.exit(1);
}

function usage() {
  const text = fs.readFileSync(__filename, "utf8");
  const lines = text.split(/\r?\n/).filter((line) => line.startsWith("//"));
  console.log(lines.map((line) => line.replace(/^\/\/ ?/, "")).join("\n"));
}

function parseList(value, name) {
  const parts = value.split(",").map((part) => part.trim()).filter(Boolean);
  if (parts.length === 0) fail("--" + name + " needs a comma-separated list");
  return parts.map((part) => {
    const number = Number(part);
    if (!Number.isInteger(number)) fail("--" + name + " contains a non-integer value: " + part);
    return number;
  });
}

function parseSparkles(value) {
  const points = [];
  for (const item of value.split(";").map((part) => part.trim()).filter(Boolean)) {
    const parts = item.split(",").map((part) => part.trim());
    if (parts.length !== 2) fail("--sparkles item must be x,y: " + item);
    const x = Number(parts[0]);
    const y = Number(parts[1]);
    if (!Number.isInteger(x) || !Number.isInteger(y)) fail("--sparkles item must be integers: " + item);
    points.push([x, y]);
  }
  return points;
}

function parseArgs(argv) {
  const args = argv.slice();
  if (args.length === 0 || args.includes("--help") || args.includes("-h")) {
    usage();
    process.exit(args.length === 0 ? 1 : 0);
  }

  let config = {};
  const first = args[0];
  if (!first.startsWith("-")) {
    if (Object.prototype.hasOwnProperty.call(PRESETS, first)) {
      config = JSON.parse(JSON.stringify(PRESETS[first]));
      args.shift();
    } else {
      if (args.length < 2 || args[1].startsWith("-")) {
        fail("expected <sprite.json> <OutputPilotData.swift> after " + first);
      }
      config.input = args[0];
      config.output = args[1];
      config.source = args[0].replace(/\\/g, "/");
      args.splice(0, 2);
    }
  }

  while (args.length > 0) {
    const flag = args.shift();
    const readValue = () => {
      const value = args.shift();
      if (value === undefined) fail(flag + " needs a value");
      return value;
    };
    switch (flag) {
      case "--enum":
        config.enumName = readValue();
        break;
      case "--source":
        config.source = readValue().replace(/\\/g, "/");
        break;
      case "--credit":
        config.credit = readValue();
        break;
      case "--glow": {
        const values = parseList(readValue(), "glow");
        if (values.length !== 4) fail("--glow expects minX,maxX,minY,maxY");
        config.glow = Object.assign({}, config.glow, {
          minX: values[0],
          maxX: values[1],
          minY: values[2],
          maxY: values[3]
        });
        break;
      }
      case "--glow-blend": {
        if (!config.glow) fail("--glow-blend needs --glow (or a preset)");
        config.glow.blend = Number(readValue());
        break;
      }
      case "--glow-colors":
        if (!config.glow) config.glow = {};
        config.glow.colors = parseList(readValue(), "glow-colors");
        break;
      case "--sparkles":
        config.sparkles = parseSparkles(readValue());
        break;
      case "--background":
        config.background = Number(readValue());
        break;
      default:
        fail("unknown option " + flag);
    }
  }

  if (!config.input || !config.output) fail("missing input or output path");
  if (!config.enumName) {
    config.enumName = path.basename(config.output).replace(/\.swift$/i, "");
  }
  if (!config.glow) fail("missing glow box (--glow minX,maxX,minY,maxY)");
  if (config.glow.blend === undefined) config.glow.blend = 0.45;
  return config;
}

function rgbFromHex(hex) {
  return [0, 2, 4].map((offset) => parseInt(hex.slice(offset, offset + 2), 16));
}

function hslFromHex(hex) {
  const [r8, g8, b8] = rgbFromHex(hex);
  const r = r8 / 255;
  const g = g8 / 255;
  const b = b8 / 255;
  const max = Math.max(r, g, b);
  const min = Math.min(r, g, b);
  const l = (max + min) / 2;
  let h = 0;
  let s = 0;
  if (max !== min) {
    const d = max - min;
    s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
    if (max === r) h = (g - b) / d + (g < b ? 6 : 0);
    else if (max === g) h = (b - r) / d + 2;
    else h = (r - g) / d + 4;
    h *= 60;
  }
  return { h, s, l };
}

function glowFamily(hex) {
  const { h, s } = hslFromHex(hex);
  if (s >= 0.35 && h >= 35 && h <= 65) return "yellow";
  if (s >= 0.2 && h >= 150 && h <= 200) return "teal";
  return null;
}

function blendTowardWhite(hex, amount) {
  const channels = rgbFromHex(hex).map((value) => Math.round(value + (255 - value) * amount));
  return channels.map((value) => value.toString(16).padStart(2, "0")).join("");
}

function validatePatch(patch, name, width, height, paletteCount) {
  if (!Array.isArray(patch)) fail(name + " must be an array of [x, y, index]");
  return patch.map((pixel, index) => {
    if (!Array.isArray(pixel) || pixel.length !== 3 || !pixel.every(Number.isInteger)) {
      fail(name + "[" + index + "] must be [x, y, index]");
    }
    const [x, y, colorIndex] = pixel;
    if (x < 0 || x >= width || y < 0 || y >= height) {
      fail(name + "[" + index + "] is outside the " + width + "x" + height + " sprite: " + pixel.join(","));
    }
    if (colorIndex < 0 || colorIndex >= paletteCount) {
      fail(name + "[" + index + "] palette index out of range: " + colorIndex);
    }
    return { x, y, index: colorIndex };
  });
}

function buildSwift(config) {
  const inputPath = path.isAbsolute(config.input) ? config.input : path.join(REPO_ROOT, config.input);
  let data;
  try {
    data = JSON.parse(fs.readFileSync(inputPath, "utf8"));
  } catch (error) {
    fail("could not read " + config.input + ": " + error.message);
  }

  if (!Array.isArray(data.palette) || data.palette.length === 0 || data.palette.length > ALPHABET.length) {
    fail("palette must contain 1 to " + ALPHABET.length + " colours");
  }
  for (const hex of data.palette) {
    if (typeof hex !== "string" || !/^[0-9a-fA-F]{6}$/.test(hex)) fail("invalid palette colour: " + hex);
  }
  if (!Array.isArray(data.rows) || data.rows.length === 0) fail("rows must be a non-empty array");
  const width = data.rows[0].length;
  const height = data.rows.length;
  if (width <= 0) fail("sprite rows are empty");
  for (let y = 0; y < height; y++) {
    const row = data.rows[y];
    if (typeof row !== "string" || row.length !== width) {
      fail("row " + y + " has width " + (row ? row.length : 0) + ", expected " + width);
    }
    for (let x = 0; x < width; x++) {
      if (ALPHABET.indexOf(row[x]) < 0 || ALPHABET.indexOf(row[x]) >= data.palette.length) {
        fail("row " + y + " column " + x + " has unknown character " + JSON.stringify(row[x]));
      }
    }
  }

  const blink = validatePatch(data.blink || [], "blink", width, height, data.palette.length);
  const sing = validatePatch(data.sing || [], "sing", width, height, data.palette.length);

  let backgroundIndex = config.background;
  if (backgroundIndex === undefined) {
    backgroundIndex = ALPHABET.indexOf(data.rows[0][0]);
  }
  if (!Number.isInteger(backgroundIndex) || backgroundIndex < 0 || backgroundIndex >= data.palette.length) {
    fail("background palette index is out of range: " + backgroundIndex);
  }
  const backgroundChar = ALPHABET[backgroundIndex];

  const glow = config.glow;
  if (![glow.minX, glow.maxX, glow.minY, glow.maxY].every(Number.isInteger)) {
    fail("glow box bounds must be integers");
  }
  if (glow.minX < 0 || glow.maxX >= width || glow.minY < 0 || glow.maxY >= height ||
      glow.minX > glow.maxX || glow.minY > glow.maxY) {
    fail("glow box is out of bounds: " + [glow.minX, glow.maxX, glow.minY, glow.maxY].join(","));
  }
  if (!(glow.blend >= 0 && glow.blend <= 1)) fail("glow blend must be between 0 and 1");

  const inGlowBox = new Set();
  for (let y = glow.minY; y <= glow.maxY; y++) {
    for (let x = glow.minX; x <= glow.maxX; x++) {
      const colorIndex = ALPHABET.indexOf(data.rows[y][x]);
      if (colorIndex >= 0 && colorIndex < data.palette.length) inGlowBox.add(colorIndex);
    }
  }

  let glowIndices;
  if (glow.colors) {
    glowIndices = Array.from(new Set(glow.colors)).sort((a, b) => a - b);
    for (const index of glowIndices) {
      if (!Number.isInteger(index) || index < 0 || index >= data.palette.length) {
        fail("glow colour index out of range: " + index);
      }
    }
  } else {
    glowIndices = Array.from(inGlowBox).filter((index) => glowFamily(data.palette[index]) !== null);
  }
  if (glowIndices.length === 0) fail("no yellow or teal/cyan palette colours found in the glow box");
  glowIndices.sort((a, b) => a - b);

  const sparkles = (config.sparkles || []).map(([x, y], index) => {
    if (!Number.isInteger(x) || !Number.isInteger(y) || x < 0 || x >= width || y < 0 || y >= height) {
      fail("sparkle " + index + " is outside the " + width + "x" + height + " sprite: " + x + "," + y);
    }
    if (data.rows[y][x] !== backgroundChar) {
      fail("sparkle " + index + " at " + x + "," + y + " is not on the background colour");
    }
    return { x, y };
  });

  const lines = [];
  lines.push(...LICENSE_HEADER);
  lines.push("// GENERATED from " + config.source + " — do not edit by hand.");
  if (config.credit) lines.push("// " + config.credit);
  lines.push("");
  lines.push("/// The built-in pilot portrait (" + width + "x" + height + ", " + data.palette.length +
    " colours) with its animation overlays.");
  lines.push("nonisolated enum " + config.enumName + " {");
  lines.push("    static let width = " + width);
  lines.push("    static let height = " + height);
  lines.push("");
  lines.push("    /// Row characters map to palette indices through `alphabet`.");
  lines.push("    static let alphabet = " + JSON.stringify(ALPHABET.slice(0, data.palette.length)));
  lines.push("");
  lines.push("    static let palette: [UInt32] = [");
  data.palette.forEach((hex, index) => {
    const comma = index < data.palette.length - 1 ? "," : "";
    lines.push("        0x" + hex.toLowerCase() + comma);
  });
  lines.push("    ]");
  lines.push("");
  lines.push("    static let rows: [String] = [");
  data.rows.forEach((row, index) => {
    const comma = index < data.rows.length - 1 ? "," : "";
    lines.push("        " + JSON.stringify(row) + comma);
  });
  lines.push("    ]");
  lines.push("");

  const emitPatch = (name, comment, patch) => {
    lines.push("    /// " + comment);
    lines.push("    static let " + name + ": [PilotPixel] = [");
    patch.forEach((pixel, index) => {
      const comma = index < patch.length - 1 ? "," : "";
      lines.push("        PilotPixel(x: " + pixel.x + ", y: " + pixel.y + ", index: " + pixel.index + ")" + comma);
    });
    lines.push("    ]");
    lines.push("");
  };
  emitPatch("blinkPatch", "Blink frame overlay (closed eyes).", blink);
  emitPatch("singPatch", "Sing frame overlay (open mouth).", sing);

  lines.push("    /// Headset glow: inside `glowRect` (inclusive pixel bounds), these palette indices are recoloured.");
  lines.push("    static let glowMinX = " + glow.minX);
  lines.push("    static let glowMaxX = " + glow.maxX);
  lines.push("    static let glowMinY = " + glow.minY);
  lines.push("    static let glowMaxY = " + glow.maxY);
  lines.push("    static let glowColors: [Int: UInt32] = [");
  glowIndices.forEach((index, position) => {
    const comma = position < glowIndices.length - 1 ? "," : "";
    const blended = blendTowardWhite(data.palette[index], glow.blend);
    lines.push("        " + index + ": 0x" + blended + comma);
  });
  lines.push("    ]");
  lines.push("");
  lines.push("    /// Sparkle centres, drawn as a dot plus, at full phase, a + of the accent.");
  lines.push("    static let sparkles: [PilotPixel] = [");
  sparkles.forEach((sparkle, index) => {
    const comma = index < sparkles.length - 1 ? "," : "";
    lines.push("        PilotPixel(x: " + sparkle.x + ", y: " + sparkle.y + ", index: 0)" + comma);
  });
  lines.push("    ]");
  lines.push("}");
  lines.push("");

  return {
    swift: lines.join("\n"),
    summary: {
      width,
      height,
      colours: data.palette.length,
      glowIndices,
      sparkles: sparkles.length,
      enumName: config.enumName,
      output: config.output
    }
  };
}

if (require.main === module) {
  const config = parseArgs(process.argv.slice(2));
  const result = buildSwift(config);
  const outputPath = path.isAbsolute(config.output) ? config.output : path.join(REPO_ROOT, config.output);
  fs.mkdirSync(path.dirname(outputPath), { recursive: true });
  fs.writeFileSync(outputPath, result.swift, "utf8");
  const s = result.summary;
  console.log(
    "Wrote " + s.output + " — enum " + s.enumName + ", " + s.width + "x" + s.height + ", " +
    s.colours + " colours, glow colours [" + s.glowIndices.join(", ") + "], " + s.sparkles + " sparkles"
  );
}

module.exports = { buildSwift, blendTowardWhite, glowFamily, PRESETS };
