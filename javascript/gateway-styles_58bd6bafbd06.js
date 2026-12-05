#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "3a61e316cf5daf2b91b03ba5326bf56bfb4a74f20b0f5a8f2a074677039e3495", "source_sha256": "47d390b58fc734629c213c66e58cb7f0c68bbd896bac294215d12289e5e21c07", "target_language": "javascript"}
// gateway-styles.css — portiert nach javascript
// Quelle: css, OpenClaw@main:examples/gateway-styles.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

'use strict';

const fs = require('node:fs');
const path = require('node:path');

/* --- Kleine CSS-Bausteine -------------------------------------------- */

const decl = (prop, value) => ({ prop, value });

const rule = (selector, decls, options = {}) => ({
  type: 'rule',
  selector,
  decls,
  compact: options.compact === true,
  align: options.align === true,
});

const comment = (text) => ({ type: 'comment', text });

/* --- Serialisierung --------------------------------------------------- */

function formatDeclarations(decls, indent, align) {
  let width = 0;
  if (align && decls.length > 0) {
    width = Math.max(...decls.map((d) => d.prop.length + 1)) + 2;
  }
  return decls
    .map((d) => {
      const head = `${d.prop}:`;
      const prefix = align ? head.padEnd(width) : `${head} `;
      return `${indent}${prefix}${d.value};`;
    })
    .join('\n');
}

function serialize(node, indent = '') {
  if (node.type === 'comment') {
    return `${indent}/* ${node.text} */`;
  }
  if (node.type === 'rule') {
    if (node.compact) {
      const body = node.decls.map((d) => `${d.prop}: ${d.value};`).join(' ');
      return `${indent}${node.selector} { ${body} }`;
    }
    const body = formatDeclarations(node.decls, indent + '  ', node.align);
    return `${indent}${node.selector} {\n${body}\n${indent}}`;
  }
  throw new Error(`Unbekannter Knoten: ${node.type}`);
}

function render(nodes) {
  return nodes.map((node) => serialize(node)).join('\n\n') + '\n';
}

/* --- Aufbau des Stylesheets ------------------------------------------- */

function buildStylesheet() {
  return [
    comment('OpenClaw Gateway Dashboard'),

    rule(
      '*, *::before, *::after',
      [
        decl('box-sizing', 'border-box'),
        decl('margin', '0'),
        decl('padding', '0'),
      ],
      { compact: true }
    ),

    rule(
      ':root',
      [
        decl('--bg', '#0d1117'),
        decl('--surface', '#161b22'),
        decl('--border', '#30363d'),
        decl('--text', '#e6edf3'),
        decl('--muted', '#8b949e'),
        decl('--green', '#3fb950'),
        decl('--yellow', '#d29922'),
        decl('--red', '#f85149'),
        decl('--accent', '#58a6ff'),
      ],
      { align: true }
    ),

    rule('body', [
      decl('background', 'var(--bg)'),
      decl('color', 'var(--text)'),
      decl('font-family', '-apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif'),
      decl('min-height', '100vh'),
    ]),

    rule('header', [
      decl('display', 'flex'),
      decl('align-items', 'center'),
      decl('gap', '1rem'),
      decl('padding', '1.25rem 2rem'),
      decl('border-bottom', '1px solid var(--border)'),
      decl('background', 'var(--surface)'),
    ]),

    rule(
      'header h1',
      [decl('font-size', '1.25rem'), decl('color', 'var(--accent)')],
      { compact: true }
    ),

    rule('.badge', [
      decl('padding', '.25rem .75rem'),
      decl('border-radius', '999px'),
      decl('font-size', '.75rem'),
      decl('font-weight', '600'),
      decl('background', 'var(--border)'),
      decl('color', 'var(--muted)'),
    ]),

    rule(
      '.badge.ok',
      [decl('background', '#1a3a2a'), decl('color', 'var(--green)')],
      { compact: true }
    ),

    rule(
      '.badge.warn',
      [decl('background', '#3a2e0a'), decl('color', 'var(--yellow)')],
      { compact: true }
    ),

    rule(
      '.badge.error',
      [decl('background', '#3a1010'), decl('color', 'var(--red)')],
      { compact: true }
    ),

    rule(
      'main',
      [
        decl('padding', '2rem'),
        decl('max-width', '960px'),
        decl('margin', '0 auto'),
      ],
      { compact: true }
    ),

    rule('.grid', [
      decl('display', 'grid'),
      decl('grid-template-columns', 'repeat(auto-fit, minmax(260px, 1fr))'),
      decl('gap', '1rem'),
      decl('margin-bottom', '2rem'),
    ]),

    rule('.card', [
      decl('background', 'var(--surface)'),
      decl('border', '1px solid var(--border)'),
      decl('border-radius', '8px'),
      decl('padding', '1.25rem'),
      decl('position', 'relative'),
    ]),

    rule(
      '.card h2',
      [decl('font-size', '1rem'), decl('margin-bottom', '.25rem')],
      { compact: true }
    ),

    rule(
      '.card .endpoint',
      [decl('font-size', '.8rem'), decl('color', 'var(--muted)')],
      { compact: true }
    ),

    rule('.status-dot', [
      decl('position', 'absolute'),
      decl('top', '1.25rem'),
      decl('right', '1.25rem'),
      decl('width', '10px'),
      decl('height', '10px'),
      decl('border-radius', '50%'),
      decl('background', 'var(--border)'),
    ]),

    rule(
      '.status-dot.green',
      [
        decl('background', 'var(--green)'),
        decl('box-shadow', '0 0 6px var(--green)'),
      ],
      { compact: true }
    ),

    rule(
      '.status-dot.red',
      [
        decl('background', 'var(--red)'),
        decl('box-shadow', '0 0 6px var(--red)'),
      ],
      { compact: true }
    ),

    rule(
      '.metrics h2',
      [decl('font-size', '1rem'), decl('margin-bottom', '1rem')],
      { compact: true }
    ),

    rule('table', [
      decl('width', '100%'),
      decl('border-collapse', 'collapse'),
      decl('font-size', '.875rem'),
    ]),

    rule('th, td', [
      decl('padding', '.625rem 1rem'),
      decl('text-align', 'left'),
      decl('border-bottom', '1px solid var(--border)'),
    ]),

    rule(
      'th',
      [decl('color', 'var(--muted)'), decl('font-weight', '500')],
      { compact: true }
    ),

    rule(
      'tr:last-child td',
      [decl('border-bottom', 'none')],
      { compact: true }
    ),
  ];
}

/* --- Kommandozeile ---------------------------------------------------- */

function main(argv) {
  const target = argv[2] ?? 'gateway-styles.css';
  const css = render(buildStylesheet());

  if (target === '-') {
    process.stdout.write(css);
    return;
  }

  const absolute = path.resolve(target);
  fs.mkdirSync(path.dirname(absolute), { recursive: true });
  fs.writeFileSync(absolute, css, 'utf8');
  process.stderr.write(`Stylesheet geschrieben: ${absolute}\n`);
}

try {
  main(process.argv);
} catch (error) {
  process.stderr.write(`Fehler: ${error.message}\n`);
  process.exitCode = 1;
}
