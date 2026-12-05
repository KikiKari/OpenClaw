#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "50dcbe4b33ae78e8c8c879b887e8c00081488eee5152c7e03c67285e5774297b", "source_sha256": "735fe4b2c74b10f265f715cd4e85d574f46a7132d2e592703b5e712888470105", "target_language": "javascript"}
// index.html — portiert nach javascript
// Quelle: html, OpenClaw@main:index.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

'use strict';

const fs = require('node:fs');
const path = require('node:path');

// Elemente ohne Inhalt und ohne schliessendes Tag
const VOID_ELEMENTS = new Set([
  'area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input',
  'link', 'meta', 'param', 'source', 'track', 'wbr',
]);

// Ab dieser Breite werden Attribute auf eigene Zeilen umgebrochen
const MAX_INLINE_WIDTH = 80;
const INDENT = '  ';

/* ---------- Knoten ---------- */

function doctype(name) {
  return { type: 'doctype', name };
}

function element(tag, attrs = {}, children = []) {
  return { type: 'element', tag, attrs, children };
}

function textNode(value) {
  return { type: 'text', value };
}

function commentNode(lines) {
  return { type: 'comment', lines };
}

/* ---------- Maskierung ---------- */

function escapeText(value) {
  return String(value)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
}

function escapeAttribute(value) {
  return String(value)
    .replace(/&/g, '&amp;')
    .replace(/"/g, '&quot;');
}

/* ---------- Serialisierung ---------- */

function serializeAttributes(attrs) {
  return Object.entries(attrs).map(([name, value]) =>
    value === true ? name : `${name}="${escapeAttribute(value)}"`
  );
}

function serializeComment(node, depth) {
  const indent = INDENT.repeat(depth);
  const inner = INDENT.repeat(depth + 1);
  const body = node.lines.map((line) => (line.length > 0 ? inner + line : ''));
  return [indent + '<!--', ...body, indent + '-->'].join('\n');
}

function serializeElement(node, depth) {
  const indent = INDENT.repeat(depth);
  const attrParts = serializeAttributes(node.attrs);
  const isVoid = VOID_ELEMENTS.has(node.tag);
  const closing = isVoid ? ' />' : '>';

  const inlineOpen =
    indent +
    `<${node.tag}` +
    (attrParts.length > 0 ? ' ' + attrParts.join(' ') : '') +
    closing;

  let open;
  if (attrParts.length === 0 || inlineOpen.length <= MAX_INLINE_WIDTH) {
    open = inlineOpen;
  } else {
    const inner = INDENT.repeat(depth + 1);
    open = [
      `${indent}<${node.tag}`,
      ...attrParts.map((part) => inner + part),
      indent + closing.trimStart(),
    ].join('\n');
  }

  if (isVoid) {
    return open;
  }

  if (node.children.length === 0) {
    return open.includes('\n')
      ? `${open}\n${indent}</${node.tag}>`
      : `${open}</${node.tag}>`;
  }

  // Einzelner Textknoten bleibt in derselben Zeile
  if (node.children.length === 1 && node.children[0].type === 'text') {
    return `${open}${escapeText(node.children[0].value)}</${node.tag}>`;
  }

  const inner = node.children
    .map((child) => serializeNode(child, depth + 1))
    .join('\n');

  return `${open}\n${inner}\n${indent}</${node.tag}>`;
}

function serializeNode(node, depth) {
  switch (node.type) {
    case 'doctype':
      return `${INDENT.repeat(depth)}<!DOCTYPE ${node.name}>`;
    case 'comment':
      return serializeComment(node, depth);
    case 'text':
      return INDENT.repeat(depth) + escapeText(node.value);
    case 'element':
      return serializeElement(node, depth);
    default:
      throw new Error(`Unbekannter Knotentyp: ${node.type}`);
  }
}

function serializeDocument(nodes) {
  return nodes.map((node) => serializeNode(node, 0)).join('\n') + '\n';
}

/* ---------- Dokumentaufbau ---------- */

function buildDocument() {
  return [
    doctype('html'),
    element('html', { lang: 'de' }, [
      element('head', {}, [
        element('meta', { charset: 'utf-8' }),
        element('link', { rel: 'icon', href: '/favicon.ico' }),
        element('meta', {
          name: 'viewport',
          content: 'width=device-width, initial-scale=1',
        }),
        element('meta', { name: 'theme-color', content: '#0b1020' }),
        element('meta', {
          name: 'description',
          content:
            'OpenClaw Startseite für Repository, Dokumentation und Frontend-Branch.',
        }),
        element('link', { rel: 'apple-touch-icon', href: '/logo192.png' }),
        commentNode([
          'manifest.json provides metadata used when your web app is installed on a',
          "user's mobile device or desktop. See https://developers.google.com/web/fundamentals/web-app-manifest/",
        ]),
        element('link', { rel: 'manifest', href: '/manifest.json' }),
        element('title', {}, [textNode('OpenClaw')]),
      ]),
      element('body', {}, [
        element('noscript', {}, [
          textNode('You need to enable JavaScript to run this app.'),
        ]),
        element('div', { id: 'root' }),
        commentNode([
          'This HTML file is a template.',
          'If you open it directly in the browser, you will see an empty page.',
          '',
          'You can add webfonts, meta tags, or analytics to this file.',
          'The build step will place the bundled scripts into the <body> tag.',
          '',
          'To begin the development, run `npm start` or `yarn start`.',
          'To create a production bundle, use `npm run build` or `yarn build`.',
        ]),
      ]),
    ]),
    element('script', { type: 'module', src: '/src/index.jsx' }),
  ];
}

/* ---------- Kommandozeile ---------- */

function main(argv) {
  const target = argv[2];

  if (!target) {
    process.stderr.write(
      'Aufruf: index.js <ausgabedatei>\n' +
        'Erzeugt das OpenClaw-HTML-Dokument und schreibt es in die angegebene Datei.\n'
    );
    return 1;
  }

  const outputPath = path.resolve(process.cwd(), target);
  const html = serializeDocument(buildDocument());

  fs.mkdirSync(path.dirname(outputPath), { recursive: true });
  fs.writeFileSync(outputPath, html, 'utf8');

  process.stdout.write(`Geschrieben: ${outputPath}\n`);
  return 0;
}

process.exitCode = main(process.argv);
