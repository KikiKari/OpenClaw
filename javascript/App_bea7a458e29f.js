#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "4a3f4f24951b9c21aa1472fd4ee46511fbf3f02d792d9ddd9bba195112994692", "source_sha256": "08fdd65a33a6ec90261b4ce48be82ca8338400da1b321dfc70a57bedabfa45aa", "target_language": "javascript"}
// App.css — portiert nach javascript
// Quelle: css, OpenClaw@main:src/App.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

'use strict';

const fs = require('node:fs');
const path = require('node:path');

// --- CSS-AST ---------------------------------------------------------------
// Das Stylesheet wird als Baum aus Regeln, At-Rules und Deklarationen
// aufgebaut und erst am Ende nach CSS-Text serialisiert.

function decl(property, value) {
  return { type: 'declaration', property, value };
}

function rule(selector, declarations) {
  return { type: 'rule', selector, declarations };
}

function atRule(name, params, children) {
  return { type: 'at-rule', name, params, children };
}

// --- Serialisierung --------------------------------------------------------

const INDENT = '  ';

function pad(level) {
  return INDENT.repeat(level);
}

function serializeDeclaration(declaration, level) {
  const prefix = pad(level);
  const { property, value } = declaration;

  if (Array.isArray(value)) {
    // Mehrzeilige Werte (z. B. mehrere Hintergrund-Ebenen) werden eingerueckt.
    const inner = pad(level + 1);
    const lines = value.map((line) => inner + line).join('\n');
    return `${prefix}${property}:\n${lines};`;
  }

  return `${prefix}${property}: ${value};`;
}

function serializeNode(node, level) {
  const prefix = pad(level);

  if (node.type === 'rule') {
    const selector = node.selector
      .split('\n')
      .map((line) => prefix + line)
      .join('\n');
    const body = node.declarations
      .map((declaration) => serializeDeclaration(declaration, level + 1))
      .join('\n');
    return `${selector} {\n${body}\n${prefix}}`;
  }

  if (node.type === 'at-rule') {
    const header = `${prefix}@${node.name}${node.params ? ` ${node.params}` : ''}`;
    if (!node.children || node.children.length === 0) {
      return `${header};`;
    }
    const body = node.children
      .map((child) => serializeNode(child, level + 1))
      .join('\n\n');
    return `${header} {\n${body}\n${prefix}}`;
  }

  throw new Error(`Unbekannter CSS-Knoten: ${node.type}`);
}

function serializeStylesheet(nodes) {
  return nodes.map((node) => serializeNode(node, 0)).join('\n\n') + '\n';
}

// --- Das Dokument ----------------------------------------------------------

const stylesheet = [
  rule(':root', [
    decl('color-scheme', 'dark'),
    decl(
      'font-family',
      'Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif'
    ),
    decl('background', '#0b1020'),
    decl('color', '#eef2ff'),
  ]),

  rule('*', [decl('box-sizing', 'border-box')]),

  rule('body', [
    decl('margin', '0'),
    decl('min-width', '320px'),
    decl('min-height', '100vh'),
    decl('background', [
      'radial-gradient(circle at 20% 20%, rgba(56, 189, 248, 0.22), transparent 30rem),',
      'radial-gradient(circle at 80% 10%, rgba(168, 85, 247, 0.2), transparent 28rem),',
      'linear-gradient(135deg, #050816 0%, #111827 55%, #172033 100%)',
    ]),
  ]),

  rule('.page-shell', [
    decl('min-height', '100vh'),
    decl('display', 'grid'),
    decl('place-items', 'center'),
    decl('padding', '2rem'),
  ]),

  rule('.hero-card', [
    decl('width', 'min(100%, 56rem)'),
    decl('padding', 'clamp(2rem, 6vw, 4.5rem)'),
    decl('border', '1px solid rgba(148, 163, 184, 0.28)'),
    decl('border-radius', '2rem'),
    decl('background', 'rgba(15, 23, 42, 0.72)'),
    decl('box-shadow', '0 2rem 6rem rgba(0, 0, 0, 0.35)'),
    decl('backdrop-filter', 'blur(18px)'),
  ]),

  rule('.eyebrow', [
    decl('margin', '0 0 1rem'),
    decl('color', '#67e8f9'),
    decl('font-size', '0.8rem'),
    decl('font-weight', '700'),
    decl('letter-spacing', '0.18em'),
    decl('text-transform', 'uppercase'),
  ]),

  rule('h1', [
    decl('margin', '0'),
    decl('max-width', '12ch'),
    decl('font-size', 'clamp(2.75rem, 8vw, 6rem)'),
    decl('line-height', '0.95'),
    decl('letter-spacing', '-0.06em'),
  ]),

  rule('.lead', [
    decl('margin', '1.5rem 0 0'),
    decl('max-width', '42rem'),
    decl('color', '#cbd5e1'),
    decl('font-size', 'clamp(1.05rem, 2vw, 1.35rem)'),
    decl('line-height', '1.65'),
  ]),

  rule('.link-grid', [
    decl('display', 'grid'),
    decl('gap', '0.85rem'),
    decl('margin-top', '2rem'),
  ]),

  rule('.link-grid a', [
    decl('display', 'flex'),
    decl('align-items', 'center'),
    decl('justify-content', 'space-between'),
    decl('gap', '1rem'),
    decl('padding', '1rem 1.15rem'),
    decl('border', '1px solid rgba(148, 163, 184, 0.25)'),
    decl('border-radius', '1rem'),
    decl('color', '#f8fafc'),
    decl('text-decoration', 'none'),
    decl('background', 'rgba(255, 255, 255, 0.06)'),
  ]),

  rule('.link-grid a:hover,\n.link-grid a:focus-visible', [
    decl('border-color', 'rgba(103, 232, 249, 0.75)'),
    decl('outline', 'none'),
    decl('background', 'rgba(103, 232, 249, 0.12)'),
  ]),
];

// --- Einstiegspunkt --------------------------------------------------------

function main(argv) {
  const target = argv[2];

  if (!target) {
    process.stderr.write('Aufruf: node app.js <ausgabedatei.css>\n');
    process.exitCode = 1;
    return;
  }

  const css = serializeStylesheet(stylesheet);
  const absolute = path.resolve(target);
  fs.mkdirSync(path.dirname(absolute), { recursive: true });
  fs.writeFileSync(absolute, css, 'utf8');
}

main(process.argv);
