#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "5d75cb484a6ff1b6690f8516e91905258810f9d10f05220c21af30c1005d864f", "source_sha256": "daf22c296c801d3d533083361cc59fbdc22e5bfe528aa4bad1973b54cc5448a4", "target_language": "javascript"}
// index.css — portiert nach javascript
// Quelle: css, OpenClaw@main:src/index.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

'use strict';

const fs = require('node:fs');
const path = require('node:path');

const INDENT = '  ';
const CONTINUATION_INDENT = '    ';

// Eine Deklaration besteht aus Eigenschaft und einem Wert, der sich über
// mehrere Zeilen erstrecken kann (z. B. lange Schriftarten-Listen).
function declaration(property, ...valueLines) {
  return { property, valueLines };
}

function rule(selector, declarations) {
  return { selector, declarations };
}

function serializeDeclaration({ property, valueLines }) {
  const [first, ...rest] = valueLines;
  let out = `${INDENT}${property}: ${first}`;
  for (const line of rest) {
    out += `\n${CONTINUATION_INDENT}${line}`;
  }
  return `${out};`;
}

function serializeRule({ selector, declarations }) {
  const body = declarations.map(serializeDeclaration).join('\n');
  return `${selector} {\n${body}\n}`;
}

function serializeStylesheet(rules) {
  return `${rules.map(serializeRule).join('\n\n')}\n`;
}

function buildStylesheet() {
  return [
    rule('body', [
      declaration('margin', '0'),
      declaration(
        'font-family',
        "-apple-system, BlinkMacSystemFont, 'Segoe UI', 'Roboto', 'Oxygen',",
        "'Ubuntu', 'Cantarell', 'Fira Sans', 'Droid Sans', 'Helvetica Neue',",
        'sans-serif'
      ),
      declaration('-webkit-font-smoothing', 'antialiased'),
      declaration('-moz-osx-font-smoothing', 'grayscale'),
    ]),
    rule('code', [
      declaration(
        'font-family',
        "source-code-pro, Menlo, Monaco, Consolas, 'Courier New',",
        'monospace'
      ),
    ]),
  ];
}

function main(argv) {
  const target = argv[2];
  if (!target) {
    process.stderr.write('Usage: index.js <output-file>\n');
    return 1;
  }

  const css = serializeStylesheet(buildStylesheet());
  fs.mkdirSync(path.dirname(path.resolve(target)), { recursive: true });
  fs.writeFileSync(target, css, 'utf8');
  return 0;
}

process.exitCode = main(process.argv);
