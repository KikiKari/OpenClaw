#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "6eb04397676573d93d9421a7a8fe1184d4cb066e1b29e584e80dc7db8f271253", "source_sha256": "28e9954117e8b0ac93cba76490e01c873744ca34e7151376aca39e3734475a00", "target_language": "javascript"}
// subheader.html — portiert nach javascript
// Quelle: html, Manager: subheader.html
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';

const fs = require('fs');

function escapeAttr(value) {
  return String(value)
    .replace(/&/g, '&amp;')
    .replace(/"/g, '&quot;');
}

// Baut ein Element aus Tag, Attributen (Reihenfolge bleibt erhalten) und Kindern.
function element(tag, attrs, children) {
  const attrStr = Object.entries(attrs || {})
    .map(([key, value]) => ' ' + key + '="' + escapeAttr(value) + '"')
    .join('');
  const inner = (children || []).join('');
  return '<' + tag + attrStr + '>' + inner + '</' + tag + '>';
}

// Erzeugt den Subheader entsprechend der Originalstruktur.
function buildSubheader() {
  const link = element('a', { id: 'current-docs-link' }, [
    '\n      Go to the latest version of this document.\n    ',
  ]);

  const col = element('div', { class: 'col-sm-12' }, [
    '\n    ',
    link,
    '\n  ',
  ]);

  const scriptEl = element('script', {
    src: 'stable-link.js',
    type: 'text/javascript',
  }, []);

  const container = element('div', {
    style: 'display: none',
    id: 'current-docs-container',
    class: 'container',
  }, [
    '\n  ',
    col,
    '\n\n  ',
    scriptEl,
    '\n',
  ]);

  return container + '\n';
}

function main() {
  const outPath = process.argv[2];
  if (!outPath) {
    process.stderr.write('Usage: node subheader.js <output-file>\n');
    process.exit(1);
  }
  fs.writeFileSync(outPath, buildSubheader(), 'utf8');
}

main();
