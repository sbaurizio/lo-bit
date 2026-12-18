#!/usr/bin/env node
// Lo-Bit — string catalog coverage checker.
// Scans LoBit/**/*.swift for localizable literals and prints the keys missing
// from LoBit/Localizable.xcstrings. Plain Node, no dependencies.
// Usage (from anywhere): node tools/l10n/find-missing.js
const fs = require("fs");
const path = require("path");

const REPO_ROOT = path.resolve(__dirname, "..", "..");
const ROOT = path.join(REPO_ROOT, "LoBit");
const CATALOG = path.join(ROOT, "Localizable.xcstrings");

function displayPath(file) {
  return path.relative(REPO_ROOT, file).replace(/\\/g, "/");
}

function walk(dir, out = []) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) walk(p, out);
    else if (e.name.endsWith(".swift")) out.push(p);
  }
  return out;
}

function lex(src) {
  const tokens = [];
  let i = 0, line = 1;
  const n = src.length;
  function advance(k = 1) {
    for (let t = 0; t < k; t++) {
      if (src[i] === "\n") line++;
      i++;
    }
  }
  function isIdStart(c) { return /[A-Za-z_$]/.test(c); }
  function isIdChar(c) { return /[A-Za-z0-9_$]/.test(c); }
  function skipLineComment() { while (i < n && src[i] !== "\n") advance(); }
  function skipBlockComment() {
    advance(2);
    let depth = 1;
    while (i < n && depth > 0) {
      if (src[i] === "/" && src[i + 1] === "*") { advance(2); depth++; }
      else if (src[i] === "*" && src[i + 1] === "/") { advance(2); depth--; }
      else advance();
    }
  }
  function parseString() {
    let hashes = 0;
    while (src[i] === "#") { hashes++; advance(); }
    let multiline = false;
    if (src.startsWith('"""', i)) { multiline = true; advance(3); }
    else if (src[i] === '"') { advance(1); }
    else { return null; }
    const escPrefix = "\\" + "#".repeat(hashes);
    const segments = [];
    let cur = "";
    const flush = () => { if (cur) { segments.push({ type: "text", value: cur }); cur = ""; } };
    const closeHashes = "#".repeat(hashes);
    while (i < n) {
      if (multiline ? src.startsWith('"""' + closeHashes, i) : (src[i] === '"' && src.slice(i + 1, i + 1 + hashes) === closeHashes)) {
        if (multiline) advance(3 + hashes); else advance(1 + hashes);
        break;
      }
      if (src.startsWith(escPrefix, i)) {
        advance(escPrefix.length);
        const c = src[i];
        if (c === "(") {
          advance(1);
          const start = i;
          let depth = 1;
          while (i < n && depth > 0) {
            const ch = src[i];
            if (ch === '"' || (ch === "#" && /[#"]/.test(src[i + 1] || ""))) {
              const before = i;
              const sub = parseString();
              if (sub) continue;
              if (i === before) advance();
              continue;
            }
            if (ch === "/" && src[i + 1] === "/") { skipLineComment(); continue; }
            if (ch === "/" && src[i + 1] === "*") { skipBlockComment(); continue; }
            if (ch === "(") depth++;
            else if (ch === ")") {
              depth--;
              if (depth === 0) {
                const expr = src.slice(start, i);
                advance(1);
                flush();
                segments.push({ type: "interp", expr: expr.trim() });
                break;
              }
            }
            advance();
          }
          if (depth > 0) { flush(); break; }
          continue;
        }
        if (c === "n") { cur += "\n"; advance(); }
        else if (c === "r") { cur += "\r"; advance(); }
        else if (c === "t") { cur += "\t"; advance(); }
        else if (c === "0") { cur += "\0"; advance(); }
        else if (c === "\\") { cur += "\\"; advance(); }
        else if (c === '"') { cur += '"'; advance(); }
        else if (c === "'") { cur += "'"; advance(); }
        else if (c === "u" && src[i + 1] === "{") {
          advance(2);
          let hex = "";
          while (i < n && src[i] !== "}") { hex += src[i]; advance(); }
          if (src[i] === "}") advance();
          try { cur += String.fromCodePoint(parseInt(hex, 16)); } catch { }
        } else if (c === undefined) break;
        else { cur += c; advance(); }
        continue;
      }
      if (src[i] === "\n") { cur += "\n"; advance(); continue; }
      if (src[i] === "\r") { advance(); continue; }
      cur += src[i]; advance();
    }
    flush();
    return segments;
  }
  while (i < n) {
    const c = src[i];
    if (c === "\n" || c === " " || c === "\t" || c === "\r") { advance(); continue; }
    if (c === "/" && src[i + 1] === "/") { skipLineComment(); continue; }
    if (c === "/" && src[i + 1] === "*") { skipBlockComment(); continue; }
    if (c === '"' || (c === "#" && (src[i + 1] === '"' || src[i + 1] === "#"))) {
      const tokLine = line;
      const segments = parseString();
      if (segments) tokens.push({ type: "string", segments, line: tokLine });
      else advance();
      continue;
    }
    if (c === "`") {
      const tokLine = line;
      advance();
      let s = "";
      while (i < n && src[i] !== "`") { s += src[i]; advance(); }
      if (src[i] === "`") advance();
      tokens.push({ type: "ident", value: s, escaped: true, line: tokLine });
      continue;
    }
    if (isIdStart(c)) {
      const tokLine = line;
      let s = "";
      while (i < n && isIdChar(src[i])) { s += src[i]; advance(); }
      tokens.push({ type: "ident", value: s, line: tokLine });
      continue;
    }
    if (/[0-9]/.test(c)) {
      const tokLine = line;
      let s = "";
      while (i < n && /[0-9._]/.test(src[i])) { s += src[i]; advance(); }
      tokens.push({ type: "number", value: s, line: tokLine });
      continue;
    }
    tokens.push({ type: "punct", value: c, line });
    advance();
  }
  return tokens;
}

const files = walk(ROOT).sort();
const lexed = files.map(file => ({ file, tokens: lex(fs.readFileSync(file, "utf8")) }));

// ---------- Simple type map (per file + global) for interpolation inference ----------
const fileTypes = new Map(); // file -> Map name -> Set(category)
const ENUM_CASE_TYPES = new Map(); // not deeply parsed; fallback heuristics cover
function typeCategory(typeStr) {
  if (/\b(Int|Int8|Int16|Int32|Int64|UInt|UInt8|UInt16|UInt32|UInt64|OSStatus)\b/.test(typeStr)) return "lld";
  if (/\b(Double|Float|CGFloat|TimeInterval)\b/.test(typeStr)) return "lf";
  if (/\b(String|Substring|Character|UUID|URL)\b/.test(typeStr)) return "str";
  return null;
}
function recordType(file, name, cat, line) {
  if (!cat) return;
  if (!fileTypes.has(file)) fileTypes.set(file, []);
  fileTypes.get(file).push({ name, cat, line });
}

const catalog = JSON.parse(fs.readFileSync(CATALOG, "utf8"));
const existing = new Set(Object.keys(catalog.strings));

const findings = new Map();
const unknownInterps = new Map();
const allInterpSamples = [];

function addKey(key, file, line, kind) {
  if (key === "") return;
  if (!findings.has(key)) findings.set(key, { file, line, kind });
}
function stringRawText(tok) {
  return tok.segments.map(s => s.type === "text" ? s.value : "\\(" + s.expr + ")").join("");
}
function looksString(e) {
  return (
    /\.localizedDescription\b/.test(e) ||
    /\.(title|name|artist|album|displayName|username|songName|playlistName|artistName|label|technicalCode|owner|coverArtId)\b/.test(e) ||
    /\b(playlistName|songName|username|artistName|trackName|albumName|title|name|key|domain|id|owner|preview|yearString|appVersion|buildNumber|selectedName|currentName)\b/.test(e) ||
    /(Name|String|Version|Number)$/.test(e.replace(/\?/g, "").trim())
  );
}
function looksInt(e) {
  return (
    /\.count\b/.test(e) ||
    /\.(songCount|tracksCount|totalTracksCount|downloadedTracksCount|addableCount)\b/.test(e) ||
    /\.addableCount\(/.test(e) ||
    /Count\b/.test(e) ||
    /\.(streakDays|totalUniqueTracks|totalTracksPlayed|totalUniqueArtists|rank|trackNumber)\b/.test(e) ||
    /\b(Int|Int64|Int32)\(/.test(e) ||
    /\b(count|code|index|year|total|minutes|hours|seconds|rank|number|trackCount|downloaded|currentYear|autoAddedCount|totalHours|totalMinutes|completed|hiddenQueued|step|sc|maxTracks|albumCount|streakDays|totalUniqueArtists|totalTracksPlayed|totalUniqueTracks)\b/.test(e)
  );
}
function lookupType(file, line, ident) {
  const list = fileTypes.get(file);
  if (!list) return null;
  let best = null;
  for (const d of list) {
    if (d.name !== ident) continue;
    if (d.line <= line && (!best || d.line > best.line)) best = d;
  }
  if (best) return best.cat;
  return null;
}
function inferPlaceholder(expr, file, line) {
  const e = expr.trim();
  const spec = e.match(/,\s*specifier:\s*"([^"]+)"/);
  if (spec) {
    const s = spec[1];
    const m = s.match(/%[0-9.]*([@a-zA-Z]+)/);
    const conv = m ? m[1][m[1].length - 1] : "";
    if (conv === "@" || conv === "s") return "%@";
    if (conv === "f" || conv === "g" || conv === "e") return "%lf";
    return "%lld";
  }
  if (/\.formatted\(/.test(e)) return "%@";
  // simple identifier: explicit type declaration in same file
  if (/^[A-Za-z_][A-Za-z0-9_]*$/.test(e)) {
    const t = lookupType(file, line, e);
    if (t) return t === "str" ? "%@" : t === "lf" ? "%lf" : "%lld";
  }
  if (/\.localizedDescription\b/.test(e)) return "%@";
  if (/^(String|String\(describing:)/.test(e)) return "%@";
  if (/\b(Double|Float|CGFloat)\(/.test(e)) return "%lf";
  if (/\.(formatted)\(/.test(e)) return "%@";
  if (/\.rawValue\b/.test(e)) return "%lld";
  if (/\.addableCount\(/.test(e) || /\.count\b/.test(e) || /Count\b/.test(e)) return "%lld";
  if (/\.(streakDays|totalUniqueTracks|totalTracksPlayed|totalUniqueArtists|rank|trackNumber)\b/.test(e)) return "%lld";
  if (/\.(title|name|artist|album|displayName|username|songName|playlistName|artistName|label|technicalCode|owner)\b/.test(e)) return "%@";
  if (/\b(yearString|appVersion|buildNumber)\b/.test(e)) return "%@";
  if (/String\b/.test(e)) return "%@";
  if (looksString(e) && !looksInt(e)) return "%@";
  if (looksInt(e)) return "%lld";
  if (/\b(totalMinutes|totalHours|fraction|progress|duration)\b/.test(e)) return "%lf";
  if (e.includes('"')) return "%@";
  if (/^[0-9]+$/.test(e)) return "%lld";
  return "?";
}

function escapePercentText(text) {
  return text.replace(/%/g, "%%");
}
function buildKey(tok, file) {
  let key = "";
  let hasInterp = false;
  for (const seg of tok.segments) {
    if (seg.type === "text") key += seg.value;
    else { hasInterp = true; key += "\u0000"; }
  }
  if (!hasInterp) return tok.segments.map(s => s.value).join("");
  let out = "";
  for (const seg of tok.segments) {
    if (seg.type === "text") out += escapePercentText(seg.value);
    else {
      const ph = inferPlaceholder(seg.expr, file, tok.line);
      allInterpSamples.push({ file, line: tok.line, expr: seg.expr, ph, text: stringRawText(tok) });
      if (ph === "?") {
        const id = file + ":" + tok.line + " " + seg.expr + " | " + stringRawText(tok);
        unknownInterps.set(id, { file, line: tok.line, expr: seg.expr, text: stringRawText(tok) });
        out += "%@";
      } else out += ph;
    }
  }
  return out;
}

function addStringToken(tok, file, kind) {
  if (tok.type !== "string") return;
  addKey(buildKey(tok, file), file, tok.line, kind);
}

function pairMap(tokens) {
  const paren = new Map();
  const brace = new Map();
  const bracket = new Map();
  const stacks = { "(": [], "{": [], "[": [] };
  for (let i = 0; i < tokens.length; i++) {
    const t = tokens[i];
    if (t.type !== "punct") continue;
    if (t.value === "(") stacks["("].push(i);
    else if (t.value === "{") stacks["{"].push(i);
    else if (t.value === "[") stacks["["].push(i);
    else if (t.value === ")") { const o = stacks["("].pop(); if (o !== undefined) { paren.set(o, i); paren.set(i, o); } }
    else if (t.value === "}") { const o = stacks["{"].pop(); if (o !== undefined) { brace.set(o, i); brace.set(i, o); } }
    else if (t.value === "]") { const o = stacks["["].pop(); if (o !== undefined) { bracket.set(o, i); bracket.set(i, o); } }
  }
  return { paren, brace, bracket };
}

function findExprEnd(tokens, start, limit) {
  let depth = 0;
  let j = start;
  while (j < limit) {
    const t = tokens[j];
    if (depth === 0) {
      if (t.type === "punct" && (t.value === "," || t.value === ";" || t.value === ")" || t.value === "]" || t.value === "}")) break;
      if (j > start && t.line > tokens[j - 1].line) {
        const p = tokens[j - 1];
        const prevCont = p.type === "punct" && ["=", "?", ":", "+", "-", "*", "/", ".", ",", "(", "[", "{", "&", "|", "!"].includes(p.value);
        const curCont = t.type === "punct" && ["?", ":", ".", ")", "]", ",", "+", "-", "*", "/", "&", "|"].includes(t.value);
        if (!prevCont && !curCont) break;
      }
    }
    if (t.type === "punct") {
      if ("([{".includes(t.value)) depth++;
      else if (")]}".includes(t.value)) {
        if (depth === 0) break;
        depth--;
      }
    }
    j++;
  }
  return j;
}

function extractExprLiterals(tokens, start, end, maps, file, kind) {
  let j = start;
  while (j < end) {
    const t = tokens[j];
    if (t.type === "string") { addStringToken(t, file, kind); j++; continue; }
    if (t.type === "punct" && t.value === "(") {
      const prev = tokens[j - 1];
      const isCall = prev && ((prev.type === "ident" && !["return", "in", "if", "else", "where", "case", "guard"].includes(prev.value)) ||
        (prev.type === "punct" && (prev.value === ")" || prev.value === "]" || prev.value === "}")));
      if (isCall) {
        const close = maps.paren.get(j);
        if (close !== undefined && close < end) { j = close + 1; continue; }
      }
    }
    if (t.type === "punct" && t.value === "[") {
      const prev = tokens[j - 1];
      // skip subscript/array contents
      const close = maps.bracket.get(j);
      if (close !== undefined && close < end) { j = close + 1; continue; }
    }
    j++;
  }
}

// ---------- Pass 1: declarations ----------
const calleeLabels = new Map(); // callee -> Set(label)
const calleeClosureLabels = new Map(); // callee -> Set(label)
const unlabeledByCallee = new Map(); // callee -> Set(param index)
const allInitLabels = new Set();
const localDecls = [];
const returnBodies = [];

function reg(map, callee, label) {
  if (!callee || !label) return;
  if (!map.has(callee)) map.set(callee, new Set());
  map.get(callee).add(label);
}
function addUnlabeled(callee, index) {
  if (!callee) return;
  if (!unlabeledByCallee.has(callee)) unlabeledByCallee.set(callee, new Set());
  unlabeledByCallee.get(callee).add(index);
}
function isLocalizableType(typeTokens) {
  if (!typeTokens.length) return false;
  const hasKey = typeTokens.some(t => t.type === "ident" && (t.value === "LocalizedStringKey" || t.value === "LocalizedStringResource"));
  if (!hasKey) return false;
  const hasParen = typeTokens.some(t => t.type === "punct" && t.value === "(");
  const hasArrow = typeTokens.some((t, i) => t.type === "punct" && t.value === "-" && typeTokens[i + 1] && typeTokens[i + 1].value === ">");
  return !hasParen && !hasArrow;
}
function isClosureLocalizableType(typeTokens) {
  const hasKey = typeTokens.some(t => t.type === "ident" && (t.value === "LocalizedStringKey" || t.value === "LocalizedStringResource"));
  if (!hasKey) return false;
  const hasArrow = typeTokens.some((t, i) => t.type === "punct" && t.value === "-" && typeTokens[i + 1] && typeTokens[i + 1].value === ">");
  return hasArrow;
}

function splitTopLevel(tokens, start, end, seps = [","]) {
  const parts = [];
  let depth = 0, angle = 0, partStart = start;
  for (let i = start; i < end; i++) {
    const t = tokens[i];
    if (t.type === "punct") {
      if (t.value === "(" || t.value === "[" || t.value === "{") depth++;
      else if (t.value === ")" || t.value === "]" || t.value === "}") depth--;
      else if (t.value === "<") angle++;
      else if (t.value === ">") { if (angle > 0) angle--; }
      if (depth === 0 && angle === 0 && seps.includes(t.value)) {
        parts.push([partStart, i]);
        partStart = i + 1;
      }
    }
  }
  parts.push([partStart, end]);
  return parts;
}
function stripModifiers(tokens, s, e) {
  while (s < e && tokens[s].type === "punct" && tokens[s].value === "@") {
    s++;
    if (s < e && tokens[s].type === "ident") s++;
    if (s < e && tokens[s].type === "punct" && tokens[s].value === "(") {
      let depth = 1; s++;
      while (s < e && depth > 0) { if (tokens[s].value === "(") depth++; else if (tokens[s].value === ")") depth--; s++; }
    }
  }
  while (s < e && tokens[s].type === "ident" && ["inout", "borrowing", "consuming", "isolated", "sending", "some", "any"].includes(tokens[s].value)) s++;
  return s;
}

// parse params from open/close paren indices; also record param types for inference
function parseParamList(tokens, openParen, closeParen, file) {
  const params = [];
  const parts = splitTopLevel(tokens, openParen + 1, closeParen, [","]);
  let paramIndex = 0;
  for (const [ps0, pe] of parts) {
    if (ps0 >= pe) continue;
    const s = stripModifiers(tokens, ps0, pe);
    if (s >= pe) { paramIndex++; continue; }
    let depth = 0, angle = 0, colon = -1;
    for (let i = s; i < pe; i++) {
      const t = tokens[i];
      if (t.type === "punct") {
        if (t.value === "(" || t.value === "[" || t.value === "{") depth++;
        else if (t.value === ")" || t.value === "]" || t.value === "}") depth--;
        else if (t.value === "<") angle++;
        else if (t.value === ">") { if (angle > 0) angle--; }
        else if (t.value === ":" && depth === 0 && angle === 0) { colon = i; break; }
      }
    }
    if (colon === -1) { paramIndex++; continue; }
    const left = tokens.slice(s, colon).filter(t => t.type === "ident" && t.value !== "_");
    const labelTokens = tokens.slice(s, colon).filter(t => t.type === "ident");
    const ext = labelTokens.length > 0 ? labelTokens[0].value : null;
    const internalName = left.length > 0 ? left[left.length - 1].value : (ext === "_" ? null : ext);
    let eq = -1;
    depth = 0; angle = 0;
    for (let i = colon + 1; i < pe; i++) {
      const t = tokens[i];
      if (t.type === "punct") {
        if (t.value === "(" || t.value === "[" || t.value === "{") depth++;
        else if (t.value === ")" || t.value === "]" || t.value === "}") depth--;
        else if (t.value === "<") angle++;
        else if (t.value === ">") { if (angle > 0) angle--; }
        else if (t.value === "=" && depth === 0 && angle === 0) { eq = i; break; }
      }
    }
    const typeEnd = eq === -1 ? pe : eq;
    const typeTokens = tokens.slice(colon + 1, typeEnd);
    const defaultTokens = eq === -1 ? [] : tokens.slice(eq + 1, pe);
    const isDirect = isLocalizableType(typeTokens);
    const isClosure = isClosureLocalizableType(typeTokens);
    if (internalName) {
      const typeStr = typeTokens.map(t => t.value).join(" ");
      recordType(file, internalName, typeCategory(typeStr), tokens[colon].line);
    }
    params.push({ ext, internalName, isDirect, isClosure, defaultRange: eq === -1 ? null : [eq + 1, pe], paramIndex });
    paramIndex++;
  }
  return params;
}

// Enum display properties whose String values are passed through LocalizedStringKey(...) at runtime
const localizableStringPropNames = new Set(["displayName", "title"]);

// Precompute maps + enclosing types for each file; also record simple property/var explicit types
for (const entry of lexed) {
  const { file, tokens } = entry;
  const maps = pairMap(tokens);
  entry.maps = maps;
  const enclType = new Array(tokens.length).fill(null);
  const braceKind = new Map();
  const typeStack = [];
  let pendingType = null;
  for (let i = 0; i < tokens.length; i++) {
    const t = tokens[i];
    if (t.type === "ident" && ["struct", "class", "enum", "extension", "actor", "protocol"].includes(t.value)) {
      const nx = tokens[i + 1];
      if (nx && nx.type === "ident") pendingType = nx.value;
    }
    if (t.type === "punct" && t.value === "{") {
      braceKind.set(i, pendingType ? "type" : "block");
      typeStack.push(pendingType);
      pendingType = null;
    } else if (t.type === "punct" && t.value === "}") {
      typeStack.pop();
    }
    let cur = null;
    for (let k = typeStack.length - 1; k >= 0; k--) if (typeStack[k]) { cur = typeStack[k]; break; }
    const tni = tokens[i + 1];
    if (t.type === "ident" && (["struct", "class", "enum", "extension", "actor", "protocol"].includes(t.value)) && tni && tni.type === "ident") cur = tni.value;
    enclType[i] = cur;
  }
  entry.enclType = enclType;
  entry.braceKind = braceKind;
  // record explicit let/var type annotations globally in file
  for (let i = 0; i < tokens.length; i++) {
    const t = tokens[i];
    if (t.type === "ident" && (t.value === "let" || t.value === "var")) {
      let j = i + 1;
      if (tokens[j] && tokens[j].type === "ident" && (tokens[j].value === "private" || tokens[j].value === "static" || tokens[j].value === "nonisolated")) {
        // shouldn't happen because let/var keyword directly precedes name, except attributes before handled below
      }
      if (tokens[j] && tokens[j].type === "ident") {
        const name = tokens[j].value;
        if (tokens[j + 1] && tokens[j + 1].type === "punct" && tokens[j + 1].value === ":") {
          let k = j + 2;
          if (tokens[k] && tokens[k].type === "ident" && tokens[k].value === "String" && tokens[k + 1] && tokens[k + 1].value === ".") {
            // String.LocalizationValue etc -> treat string
            recordType(file, name, "str", t.line);
          } else if (tokens[k] && tokens[k].type === "ident") {
            const cat = typeCategory(tokens[k].value);
            if (cat) recordType(file, name, cat, t.line);
          }
        }
      }
    }
  }
}

function blockBounds(entry, idx) {
  const { tokens, maps } = entry;
  const stack = [];
  for (let i = 0; i < idx; i++) {
    const t = tokens[i];
    if (t.type === "punct" && t.value === "{") stack.push(i);
    else if (t.type === "punct" && t.value === "}") stack.pop();
  }
  if (!stack.length) return { start: 0, end: tokens.length, open: null };
  const open = stack[stack.length - 1];
  return { start: open, end: maps.brace.get(open) ?? tokens.length, open };
}

// Pass 1: scan declarations
for (const entry of lexed) {
  const { file, tokens, maps, enclType, braceKind } = entry;
  const addDefault = (p, callee) => {
    if (!p.defaultRange) return;
    extractExprLiterals(tokens, p.defaultRange[0], p.defaultRange[1], maps, file, "default");
  };
  for (let i = 0; i < tokens.length; i++) {
    const t = tokens[i];
    if (t.type !== "ident") continue;
    if (t.value === "func") {
      const nameTok = tokens[i + 1];
      if (!nameTok || nameTok.type !== "ident") continue;
      const callee = nameTok.value;
      let j = i + 2;
      while (j < tokens.length && !(tokens[j].type === "punct" && tokens[j].value === "(")) {
        if (tokens[j].type === "punct" && tokens[j].value === "{") break;
        j++;
      }
      if (j >= tokens.length || !(tokens[j].type === "punct" && tokens[j].value === "(")) continue;
      const cp = maps.paren.get(j);
      if (cp === undefined) continue;
      const params = parseParamList(tokens, j, cp, file);
      for (const p of params) {
        if (p.isDirect) {
          if (p.ext === "_") {
            addUnlabeled(callee, p.paramIndex);
            allInitLabels.add(p.internalName);
          } else if (p.ext) reg(calleeLabels, callee, p.ext);
          addDefault(p, callee);
        }
        if (p.isClosure && p.ext && p.ext !== "_") reg(calleeClosureLabels, callee, p.ext);
      }
      // return type LocalizedStringKey / LocalizedStringResource / String.LocalizationValue
      let ret = false;
      for (let k = cp + 1; k < Math.min(tokens.length, cp + 60); k++) {
        if (tokens[k].type === "punct" && tokens[k].value === "{") break;
        if (tokens[k].type === "ident" && (tokens[k].value === "LocalizedStringKey" || tokens[k].value === "LocalizedStringResource")) {
          ret = true;
        }
        if (tokens[k].type === "ident" && tokens[k].value === "String" && tokens[k + 1] && tokens[k + 1].value === "." && tokens[k + 2] && tokens[k + 2].value === "LocalizationValue") ret = true;
      }
      if (ret) {
        let b = cp + 1;
        let depth = 0;
        while (b < tokens.length) {
          if (tokens[b].value === "(" || tokens[b].value === "[") depth++;
          else if (tokens[b].value === ")" || tokens[b].value === "]") depth--;
          else if (tokens[b].value === "{") break;
          b++;
        }
        const be = maps.brace.get(b);
        if (be !== undefined) returnBodies.push({ file, tokens, maps, start: b + 1, end: be, kind: "return-func" });
      }
    } else if (t.value === "init" && !(tokens[i - 1] && tokens[i - 1].value === ".")) {
      let j = i + 1;
      while (j < tokens.length && !(tokens[j].type === "punct" && tokens[j].value === "(")) {
        if (tokens[j].type === "punct" && tokens[j].value === "{") break;
        j++;
      }
      if (j >= tokens.length || !(tokens[j].type === "punct" && tokens[j].value === "(")) continue;
      const cp = maps.paren.get(j);
      if (cp === undefined) continue;
      const callee = enclType[i];
      const params = parseParamList(tokens, j, cp, file);
      for (const p of params) {
        if (p.isDirect) {
          if (p.ext === "_") addUnlabeled(callee, p.paramIndex);
          else if (p.ext) reg(calleeLabels, callee, p.ext);
          if (p.ext && p.ext !== "_") allInitLabels.add(p.ext);
          addDefault(p, callee);
        }
        if (p.isClosure && p.ext && p.ext !== "_") reg(calleeClosureLabels, callee, p.ext);
      }
    }
  }

  // computed String properties that are passed through LocalizedStringKey at runtime (e.g. displayName)
  if (localizableStringPropNames.size > 0) {
    for (let i = 0; i < tokens.length; i++) {
      const t = tokens[i];
      if (t.type !== "ident" || (t.value !== "let" && t.value !== "var")) continue;
      const nameTok = tokens[i + 1];
      if (!nameTok || nameTok.type !== "ident" || !localizableStringPropNames.has(nameTok.value)) continue;
      if (!(tokens[i + 2] && tokens[i + 2].value === ":")) continue;
      if (!(tokens[i + 3] && tokens[i + 3].type === "ident" && tokens[i + 3].value === "String")) continue;
      let b = i + 4;
      if (tokens[b] && tokens[b].value === "?") b++;
      if (!(tokens[b] && tokens[b].type === "punct" && tokens[b].value === "{")) continue;
      const be = maps.brace.get(b);
      if (be === undefined) continue;
      for (let j = b + 1; j < be; j++) {
        if (tokens[j].type === "ident" && tokens[j].value === "return" && tokens[j + 1] && tokens[j + 1].type === "string") {
          const st = tokens[j + 1];
          if (st.segments.every(s => s.type === "text")) addStringToken(st, file, "return-var-str:" + nameTok.value);
        }
      }
    }
  }

  // properties / variables / computed props typed LocalizedStringKey, LocalizedStringResource, String.LocalizationValue
  for (let i = 0; i < tokens.length; i++) {
    const t = tokens[i];
    if (t.type !== "ident" || (t.value !== "let" && t.value !== "var")) continue;
    const nameTok = tokens[i + 1];
    if (!nameTok || nameTok.type !== "ident") continue;
    let k = i + 2;
    if (!(tokens[k] && tokens[k].type === "punct" && tokens[k].value === ":")) continue;
    k++;
    let typeName = null;
    if (tokens[k] && tokens[k].type === "ident" && (tokens[k].value === "LocalizedStringKey" || tokens[k].value === "LocalizedStringResource")) {
      typeName = tokens[k].value;
      k++;
    } else if (tokens[k] && tokens[k].type === "ident" && tokens[k].value === "String" && tokens[k + 1] && tokens[k + 1].value === "." && tokens[k + 2] && tokens[k + 2].value === "LocalizationValue") {
      typeName = "String.LocalizationValue";
      k += 3;
    } else continue;
    // make sure this is not a closure-returning type/function param weirdness; fine
    const bb = blockBounds(entry, i);
    const isProperty = braceKind.get(bb.open) === "type";
    if (isProperty) {
      const ty = enclType[i];
      reg(calleeLabels, ty, nameTok.value);
      allInitLabels.add(nameTok.value);
    }
    const decl = { file, name: nameTok.value, declIdx: i, blockStart: bb.start, blockEnd: bb.end };
    localDecls.push(decl);
    // find top-level '=' before end of statement / brace
    let eq = -1, depth = 0, j = k;
    while (j < tokens.length && j < bb.end) {
      const tj = tokens[j];
      if (tj.type === "punct") {
        if (tj.value === "(" || tj.value === "[") depth++;
        else if (tj.value === ")" || tj.value === "]") { if (depth === 0) break; depth--; }
        else if (tj.value === "{" && depth === 0) break;
        else if (depth === 0 && tj.value === "=" && tokens[j + 1] && tokens[j + 1].value !== "=") { eq = j; break; }
        else if (depth === 0 && tj.value === ";") break;
      }
      if (depth === 0 && j > k && tj.line > tokens[j - 1].line) break;
      j++;
    }
    if (eq !== -1) {
      const es = eq + 1;
      const ee = findExprEnd(tokens, es, bb.end);
      extractExprLiterals(tokens, es, ee, maps, file, "var-init");
    }
    let jj = k;
    if (tokens[jj] && tokens[jj].type === "punct" && tokens[jj].value === "?") jj++;
    if (tokens[jj] && tokens[jj].type === "punct" && tokens[jj].value === "{") {
      const be = maps.brace.get(jj);
      if (be !== undefined) returnBodies.push({ file, tokens, maps, start: jj + 1, end: be, kind: "return-var" });
    }
  }
}

// return bodies collect strings (skip nested call parens, but descend into braces)
for (const rb of returnBodies) {
  let j = rb.start;
  while (j < rb.end) {
    const t = rb.tokens[j];
    if (t.type === "string") { addStringToken(t, rb.file, rb.kind); j++; continue; }
    if (t.type === "punct" && t.value === "(") {
      const close = rb.maps.paren.get(j);
      if (close !== undefined && close < rb.end) { j = close + 1; continue; }
    }
    if (t.type === "punct" && t.value === "[") {
      const close = rb.maps.bracket.get(j);
      if (close !== undefined && close < rb.end) { j = close + 1; continue; }
    }
    j++;
  }
}

// ---------- Pass 2: calls & direct patterns ----------
const directCallees = new Set(["Text", "Button", "Label", "Toggle", "Picker", "TextField", "SecureField", "Section", "Link", "ShareLink", "Menu", "ProgressView", "Gauge", "ContentUnavailableView", "NavigationLink", "Stepper", "DatePicker", "MultiDatePicker", "ColorPicker", "LabeledContent", "DisclosureGroup", "Tab", "TabSection", "alert", "confirmationDialog"]);
const modifierMethods = new Set(["navigationTitle", "alert", "confirmationDialog", "accessibilityLabel", "accessibilityHint", "accessibilityValue", "help", "navigationBarTitle", "searchable"]);
const toastMethods = new Set(["show", "showError", "showSuccess", "showConfirmation"]);
const pluralMethods = new Set(["plural"]);
const controlKeywords = new Set(["if", "guard", "while", "switch", "for", "catch", "return", "case", "func", "init", "subscript", "deinit", "where", "in", "as", "is", "try", "await", "some", "any"]);

function firstTopLevelComma(tokens, start, end) {
  let depth = 0;
  for (let i = start; i < end; i++) {
    const t = tokens[i];
    if (t.type === "punct") {
      if (t.value === "(" || t.value === "[" || t.value === "{") depth++;
      else if (t.value === ")" || t.value === "]" || t.value === "}") depth--;
      else if (t.value === "," && depth === 0) return i;
    }
  }
  return end;
}

for (const entry of lexed) {
  const { file, tokens, maps } = entry;
  for (let i = 0; i < tokens.length; i++) {
    const t = tokens[i];
    if (t.type === "ident") {
      if (directCallees.has(t.value) && tokens[i + 1] && tokens[i + 1].type === "punct" && tokens[i + 1].value === "(") {
        const prev = tokens[i - 1];
        if (!(prev && prev.type === "punct" && prev.value === "." && t.value !== "Section")) {
          const open = i + 1;
          const close = maps.paren.get(open);
          if (close !== undefined) {
            const comma = firstTopLevelComma(tokens, open + 1, close);
            let isVerbatim = false;
            if (tokens[open + 1] && tokens[open + 1].type === "ident" && tokens[open + 2] && tokens[open + 2].value === ":" && tokens[open + 1].value === "verbatim") isVerbatim = true;
            if (!isVerbatim) extractExprLiterals(tokens, open + 1, comma, maps, file, "direct:" + t.value);
          }
        }
      }
      if (t.value === "LocalizedStringKey" || t.value === "LocalizedStringResource") {
        if (tokens[i + 1] && tokens[i + 1].value === "(") {
          const open = i + 1;
          const close = maps.paren.get(open);
          if (close !== undefined) {
            const comma = firstTopLevelComma(tokens, open + 1, close);
            extractExprLiterals(tokens, open + 1, comma, maps, file, "direct:" + t.value);
          }
        }
      }
      if (t.value === "String" && tokens[i + 1] && tokens[i + 1].value === "(" && tokens[i + 2] && tokens[i + 2].type === "ident" && tokens[i + 2].value === "localized" && tokens[i + 3] && tokens[i + 3].value === ":") {
        const open = i + 1;
        const close = maps.paren.get(open);
        if (close !== undefined) {
          const comma = firstTopLevelComma(tokens, open + 1, close);
          extractExprLiterals(tokens, i + 4, comma, maps, file, "String(localized:)");
        }
      }
    }
    if (t.type === "punct" && t.value === "." && tokens[i + 1] && tokens[i + 1].type === "ident" && modifierMethods.has(tokens[i + 1].value) &&
      tokens[i + 2] && tokens[i + 2].value === "(") {
      const method = tokens[i + 1].value;
      const open = i + 2;
      const close = maps.paren.get(open);
      if (close !== undefined) {
        if (method === "searchable") {
          const parts = splitTopLevel(tokens, open + 1, close, [","]);
          for (const [ps, pe] of parts) {
            if (tokens[ps] && tokens[ps].type === "ident" && tokens[ps].value === "prompt" && tokens[ps + 1] && tokens[ps + 1].value === ":") {
              extractExprLiterals(tokens, ps + 2, pe, maps, file, "modifier:searchable.prompt");
            }
          }
        } else {
          const comma = firstTopLevelComma(tokens, open + 1, close);
          extractExprLiterals(tokens, open + 1, comma, maps, file, "modifier:" + method);
        }
      }
    }

    // call argument scanning
    if (t.type === "ident" && tokens[i + 1] && tokens[i + 1].type === "punct" && tokens[i + 1].value === "(") {
      const prev = tokens[i - 1];
      const beforePrev = tokens[i - 2];
      let isCall = true;
      const isDotInit = t.value === "init" && prev && prev.type === "punct" && prev.value === ".";
      if (controlKeywords.has(t.value) && !isDotInit) isCall = false;
      if (t.value === "init" && !isDotInit) isCall = false;
      if (beforePrev && beforePrev.type === "ident" && beforePrev.value === "func") isCall = false;
      if (prev && prev.type === "ident" && ["func", "struct", "class", "enum", "extension", "protocol", "actor"].includes(prev.value)) isCall = false;
      if (!isCall) continue;
      const open = i + 1;
      const close = maps.paren.get(open);
      if (close === undefined) continue;
      const callee = t.value;
      const labelSet = isDotInit ? allInitLabels : calleeLabels.get(callee);
      const closureSet = calleeClosureLabels.get(callee);
      const expected = unlabeledByCallee.get(callee);
      const toast = toastMethods.has(callee);
      const pluralCall = pluralMethods.has(callee);
      if (!labelSet && !closureSet && !expected && !toast && !pluralCall) continue;
      const parts = splitTopLevel(tokens, open + 1, close, [","]);
      let posIndex = 0;
      for (const [ps, pe] of parts) {
        if (ps >= pe) continue;
        let exprStart = ps;
        let label = null;
        if (tokens[ps].type === "ident" && tokens[ps + 1] && tokens[ps + 1].type === "punct" && tokens[ps + 1].value === ":" && ps + 2 <= pe) {
          label = tokens[ps].value;
          exprStart = ps + 2;
        }
        if (label !== null) {
          if ((labelSet && labelSet.has(label)) || (closureSet && closureSet.has(label))) {
            extractExprLiterals(tokens, exprStart, pe, maps, file, "arg:" + callee + "." + label);
          }
          if (toast && label === "subtitle") {
            extractExprLiterals(tokens, exprStart, pe, maps, file, "arg:" + callee + ".subtitle");
          }
        } else {
          if (expected && expected.has(posIndex)) {
            extractExprLiterals(tokens, exprStart, pe, maps, file, "pos:" + callee);
          }
          if (toast && posIndex === 0) {
            extractExprLiterals(tokens, exprStart, pe, maps, file, "pos:" + callee);
          }
          if (pluralCall && posIndex < 2) {
            extractExprLiterals(tokens, exprStart, pe, maps, file, "pos:plural");
          }
          posIndex++;
        }
      }
    }
  }
}

// Pass 3: assignments to local LocalizedStringKey variables
const declsByName = new Map();
for (const d of localDecls) {
  if (!declsByName.has(d.name)) declsByName.set(d.name, []);
  declsByName.get(d.name).push(d);
}
for (const entry of lexed) {
  const { file, tokens, maps } = entry;
  for (let i = 0; i < tokens.length; i++) {
    const t = tokens[i];
    if (t.type !== "ident") continue;
    const list = declsByName.get(t.value);
    if (!list) continue;
    const next = tokens[i + 1];
    if (!next || next.type !== "punct" || next.value !== "=") continue;
    const after = tokens[i + 2];
    if (after && after.type === "punct" && after.value === "=") continue;
    const prev = tokens[i - 1];
    if (prev && prev.type === "punct" && (prev.value === "." || prev.value === "=")) continue;
    let best = null;
    for (const d of list) {
      if (d.file !== file) continue;
      if (d.declIdx < i && d.blockStart < i && i < d.blockEnd) {
        if (!best || d.declIdx > best.declIdx) best = d;
      }
    }
    if (!best) continue;
    const es = i + 2;
    const ee = findExprEnd(tokens, es, best.blockEnd);
    extractExprLiterals(tokens, es, ee, maps, file, "assign:" + t.value);
  }
}

// Output
const keys = [...findings.keys()].sort((a, b) => a.localeCompare(b, "en"));
const missing = keys.filter(k => !existing.has(k));
console.log("Files scanned: " + files.length);
console.log("Keys extracted: " + keys.length);
console.log("Catalog keys: " + existing.size);
console.log("Missing keys: " + missing.length);
for (const k of missing) {
  const f = findings.get(k);
  console.log(JSON.stringify(k) + "  —  " + displayPath(f.file) + ":" + f.line + " [" + f.kind + "]");
}
if (unknownInterps.size > 0) {
  console.error("Warning: " + unknownInterps.size + " interpolation(s) had an unknown type and were treated as %@:");
  for (const u of unknownInterps.values()) {
    console.error("  " + displayPath(u.file) + ":" + u.line + "  " + u.expr);
  }
}
