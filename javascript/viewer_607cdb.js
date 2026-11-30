#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "7d1f69eadb19880308fcbc7d8ff140d26b478e5cffabfe1fc62f98a6de46970a", "source_sha256": "607cdbdcbfce529b9b5521717b1d53c64435592f99b51a89a84a23011a8372f2", "target_language": "javascript"}
// viewer.css — portiert nach javascript
// Quelle: css, Projects@abstractions:css/viewer.css
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

"use strict";

const fs = require("node:fs");
const path = require("node:path");

// ─── Datenmodell ───────────────────────────────────────────────────────────────

/**
 * Regel: ein Selektor mit einer geordneten Liste von Eigenschafts-Paaren.
 * @typedef {Object} Rule
 * @property {string} selector
 * @property {Array<[string, string]>} props
 */

/**
 * Medienabfrage: ein @media-Block mit verschachtelten Regeln.
 * @typedef {Object} MediaQuery
 * @property {string} query
 * @property {Rule[]} rules
 */

/**
 * Keyframes-Animation.
 * @typedef {Object} Keyframes
 * @property {string} name
 * @property {Array<[string, Array<[string, string]>]>} frames
 */

/**
 * Ein Element im Stylesheet (Regel, Medienabfrage oder Keyframes).
 * @typedef {Rule | MediaQuery | Keyframes} SheetItem
 */

// ─── Renderer ──────────────────────────────────────────────────────────────────

function renderProps(props, indent) {
  return props
    .map(([k, v]) => `${indent}  ${k}: ${v};`)
    .join("\n");
}

function renderRule(rule, indent = "") {
  return `${indent}${rule.selector} {\n${renderProps(rule.props, indent)}\n${indent}}`;
}

function renderMediaQuery(mq, indent = "") {
  const inner = mq.rules.map((r) => renderRule(r, indent + "  ")).join("\n\n");
  return `${indent}@media ${mq.query} {\n${inner}\n${indent}}`;
}

function renderKeyframes(kf, indent = "") {
  const frames = kf.frames
    .map(([pct, props]) => {
      return `${indent}  ${pct} {\n${renderProps(props, indent + "  ")}\n${indent}  }`;
    })
    .join("\n  ");
  return `${indent}@keyframes ${kf.name} {\n${frames}\n${indent}}`;
}

function renderSheetItem(item, indent = "") {
  if (Array.isArray(item.props)) return renderRule(item, indent);
  if (Array.isArray(item.rules)) return renderMediaQuery(item, indent);
  if (Array.isArray(item.frames)) return renderKeyframes(item, indent);
  throw new Error("Unbekanntes Sheet-Element");
}

function renderStyleSheet(items, preamble) {
  const parts = [];
  if (preamble) parts.push(preamble);
  for (const item of items) {
    parts.push(renderSheetItem(item));
  }
  return parts.join("\n\n") + "\n";
}

// ─── Stylesheet-Aufbau ─────────────────────────────────────────────────────────

const preamble = [
  "/* abstraction-provenance: {\"artifact_sha256\": \"3c2fee3368ace6d652cb25bc5a27912f14e20bd5dc8724195332d807e4e8cc45\", \"source_sha256\": \"0d4119d7df35dd4a61190d476a433ff5e11177ce59bdd9a723ae667a8580611d\", \"target_language\": \"css\"} */",
  "/* viewer.html — portiert nach css */",
  "/* Quelle: html, Projects@Telegram-Monitor:plugin/extension/viewer.html */",
  "/* Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py */",
].join("\n");

const items = [
  // :root — dunkles Farbschema
  {
    selector: ":root",
    props: [
      ["--bg", "#0f1115"],
      ["--card", "#171a21"],
      ["--line", "#262b36"],
      ["--text", "#f2f4f8"],
      ["--muted", "#9aa3b2"],
      ["--tt", "#fe2c55"],
      ["--ok", "#22c55e"],
      ["--warn", "#f59e0b"],
      ["color-scheme", "dark"],
    ],
  },

  // :root — helles Farbschema
  {
    query: "(prefers-color-scheme: light)",
    rules: [
      {
        selector: ":root",
        props: [
          ["--bg", "#f6f7f9"],
          ["--card", "#fff"],
          ["--line", "#e3e6ea"],
          ["--text", "#16191d"],
          ["--muted", "#6b7280"],
        ],
      },
    ],
  },

  // Universals
  {
    selector: "*",
    props: [["box-sizing", "border-box"]],
  },

  // body
  {
    selector: "body",
    props: [
      ["margin", "0"],
      ["background", "var(--bg)"],
      ["color", "var(--text)"],
      ["font", '15px/1.5 -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif'],
    ],
  },

  // .wrap
  {
    selector: ".wrap",
    props: [
      ["max-width", "1180px"],
      ["margin", "0 auto"],
      ["padding", "16px"],
    ],
  },

  // header
  {
    selector: "header",
    props: [
      ["display", "flex"],
      ["gap", "12px"],
      ["align-items", "center"],
      ["flex-wrap", "wrap"],
      ["margin-bottom", "12px"],
    ],
  },

  // h1
  {
    selector: "h1",
    props: [
      ["font-size", "17px"],
      ["margin", "0"],
      ["font-weight", "650"],
    ],
  },

  // .badge
  {
    selector: ".badge",
    props: [
      ["display", "inline-flex"],
      ["align-items", "center"],
      ["gap", "6px"],
      ["font-size", "11.5px"],
      ["font-weight", "700"],
      ["padding", "3px 10px"],
      ["border-radius", "99px"],
      ["background", "#2a2f3a"],
      ["color", "var(--muted)"],
    ],
  },

  // .badge.live
  {
    selector: ".badge.live",
    props: [
      ["background", "var(--tt)"],
      ["color", "#fff"],
    ],
  },

  // .badge .dot
  {
    selector: ".badge .dot",
    props: [
      ["width", "6px"],
      ["height", "6px"],
      ["border-radius", "50%"],
      ["background", "currentColor"],
    ],
  },

  // .badge.live .dot
  {
    selector: ".badge.live .dot",
    props: [["animation", "pulse 1.6s infinite"]],
  },

  // @keyframes pulse
  {
    name: "pulse",
    frames: [
      ["0%, 100%", [["opacity", "1"]]],
      ["50%", [["opacity", ".25"]]],
    ],
  },

  // input, select, button
  {
    selector: "input, select, button",
    props: [
      ["font", "inherit"],
      ["border-radius", "8px"],
      ["border", "1px solid var(--line)"],
      ["background", "var(--card)"],
      ["color", "var(--text)"],
      ["padding", "9px 12px"],
    ],
  },

  // input
  {
    selector: "input",
    props: [["min-width", "220px"]],
  },

  // button
  {
    selector: "button",
    props: [
      ["cursor", "pointer"],
      ["font-weight", "600"],
    ],
  },

  // button.primary
  {
    selector: "button.primary",
    props: [
      ["background", "var(--tt)"],
      ["border-color", "var(--tt)"],
      ["color", "#fff"],
    ],
  },

  // .row
  {
    selector: ".row",
    props: [
      ["display", "flex"],
      ["gap", "8px"],
      ["flex-wrap", "wrap"],
      ["align-items", "center"],
      ["margin-bottom", "10px"],
    ],
  },

  // .grid
  {
    selector: ".grid",
    props: [
      ["display", "grid"],
      ["grid-template-columns", "minmax(0, 2fr) minmax(280px, 1fr)"],
      ["gap", "14px"],
    ],
  },

  // @media max-width 900px → .grid
  {
    query: "(max-width: 900px)",
    rules: [
      {
        selector: ".grid",
        props: [["grid-template-columns", "1fr"]],
      },
    ],
  },

  // .card
  {
    selector: ".card",
    props: [
      ["background", "var(--card)"],
      ["border", "1px solid var(--line)"],
      ["border-radius", "12px"],
      ["padding", "14px"],
    ],
  },

  // .player
  {
    selector: ".player",
    props: [
      ["position", "relative"],
      ["width", "100%"],
      ["aspect-ratio", "9/16"],
      ["max-height", "80vh"],
      ["background", "#000"],
      ["border-radius", "12px"],
      ["overflow", "hidden"],
      ["border", "1px solid var(--line)"],
    ],
  },

  // .player iframe
  {
    selector: ".player iframe",
    props: [
      ["position", "absolute"],
      ["inset", "0"],
      ["width", "100%"],
      ["height", "100%"],
      ["border", "0"],
    ],
  },

  // .ph
  {
    selector: ".ph",
    props: [
      ["position", "absolute"],
      ["inset", "0"],
      ["display", "flex"],
      ["flex-direction", "column"],
      ["gap", "10px"],
      ["align-items", "center"],
      ["justify-content", "center"],
      ["color", "var(--muted)"],
      ["text-align", "center"],
      ["padding", "26px"],
    ],
  },

  // h2
  {
    selector: "h2",
    props: [
      ["font-size", "11.5px"],
      ["text-transform", "uppercase"],
      ["letter-spacing", ".05em"],
      ["color", "var(--muted)"],
      ["margin", "0 0 8px"],
      ["font-weight", "650"],
    ],
  },

  // .meta
  {
    selector: ".meta",
    props: [
      ["color", "var(--muted)"],
      ["font-size", "13px"],
    ],
  },

  // .strong
  {
    selector: ".strong",
    props: [
      ["color", "var(--text)"],
      ["font-weight", "600"],
    ],
  },

  // .stream
  {
    selector: ".stream",
    props: [
      ["display", "flex"],
      ["gap", "10px"],
      ["padding", "6px 0"],
      ["border-bottom", "1px solid var(--line)"],
      ["font-size", "13px"],
    ],
  },

  // .stream:last-child
  {
    selector: ".stream:last-child",
    props: [["border-bottom", "0"]],
  },

  // .stream .when
  {
    selector: ".stream .when",
    props: [
      ["color", "var(--muted)"],
      ["white-space", "nowrap"],
      ["font-variant-numeric", "tabular-nums"],
    ],
  },

  // .stream .t
  {
    selector: ".stream .t",
    props: [
      ["flex", "1"],
      ["min-width", "0"],
      ["overflow", "hidden"],
      ["text-overflow", "ellipsis"],
      ["white-space", "nowrap"],
    ],
  },

  // .stream.now
  {
    selector: ".stream.now",
    props: [
      ["color", "var(--tt)"],
      ["font-weight", "650"],
    ],
  },

  // .hint
  {
    selector: ".hint",
    props: [
      ["font-size", "12.5px"],
      ["color", "var(--muted)"],
      ["line-height", "1.45"],
      ["margin-top", "10px"],
    ],
  },

  // a
  {
    selector: "a",
    props: [["color", "var(--tt)"]],
  },

  // a:hover
  {
    selector: "a:hover",
    props: [["text-decoration", "underline"]],
  },

  // code
  {
    selector: "code",
    props: [
      ["background", "rgba(127, 127, 127, .15)"],
      ["padding", "1px 5px"],
      ["border-radius", "4px"],
      ["font-size", "12.5px"],
      ["font-family", "ui-monospace, SFMono-Regular, Menlo, monospace"],
    ],
  },
];

// ─── Hauptprogramm ─────────────────────────────────────────────────────────────

function main() {
  const args = process.argv.slice(2);
  if (args.length < 1) {
    process.stderr.write("Verwendung: node viewer.js <Zieldatei>\n");
    process.exit(1);
  }

  const outPath = path.resolve(args[0]);
  const css = renderStyleSheet(items, preamble);

  const dir = path.dirname(outPath);
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(outPath, css, "utf8");

  process.stdout.write(`Geschrieben: ${outPath} (${Buffer.byteLength(css)} Bytes)\n`);
}

main();
