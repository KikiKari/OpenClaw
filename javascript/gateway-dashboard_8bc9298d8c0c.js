#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "892a91e57c2562045a027393997a06dcf11a4dfee836d3fa412a4ead5c11014c", "source_sha256": "ea0eb33b2baa2fe609d171d70b4b6f712df52229f647c3ac02833fc01d629d35", "target_language": "javascript"}
// gateway-dashboard.html — portiert nach javascript
// Quelle: html, OpenClaw@main:examples/gateway-dashboard.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

'use strict';

const fs = require('node:fs');
const path = require('node:path');

// Elemente ohne Inhalt und ohne schliessendes Tag
const VOID_ELEMENTS = new Set([
  'area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input',
  'link', 'meta', 'param', 'source', 'track', 'wbr'
]);

function escapeText(value) {
  return String(value)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
}

function escapeAttr(value) {
  return escapeText(value).replace(/"/g, '&quot;');
}

function text(value) {
  return { type: 'text', value: String(value) };
}

function raw(value) {
  return { type: 'raw', value: String(value) };
}

function el(tag, attrs, ...children) {
  const collected = [];
  const push = (child) => {
    if (child === null || child === undefined || child === false) return;
    if (Array.isArray(child)) {
      child.forEach(push);
      return;
    }
    collected.push(child && child.type ? child : text(child));
  };
  children.forEach(push);
  return { type: 'element', tag, attrs: attrs || {}, children: collected };
}

function renderAttributes(attrs) {
  return Object.entries(attrs)
    .filter(([, value]) => value !== null && value !== undefined && value !== false)
    .map(([name, value]) => (value === true ? ` ${name}` : ` ${name}="${escapeAttr(value)}"`))
    .join('');
}

function render(node, depth) {
  const pad = '  '.repeat(depth);

  if (node.type === 'text') {
    return pad + escapeText(node.value);
  }
  if (node.type === 'raw') {
    return node.value;
  }

  const open = `<${node.tag}${renderAttributes(node.attrs)}>`;

  if (VOID_ELEMENTS.has(node.tag)) {
    return pad + open;
  }
  if (node.children.length === 0) {
    return `${pad}${open}</${node.tag}>`;
  }
  if (node.children.length === 1 && node.children[0].type === 'raw') {
    return pad + open + node.children[0].value + `</${node.tag}>`;
  }

  const inner = node.children.map((child) => render(child, depth + 1)).join('\n');
  return `${pad}${open}\n${inner}\n${pad}</${node.tag}>`;
}

function renderDocument(root) {
  return `<!DOCTYPE html>\n${render(root, 0)}\n`;
}

// Clientseitiges Skript des Dashboards (Inhalt des <script>-Elements)
const CLIENT_SCRIPT_LINES = [
  'const GATEWAY_URL = window.OPENCLAW_URL || "http://localhost:8080";',
  '',
  'async function pollStatus() {',
  '  try {',
  '    const res = await fetch(`${GATEWAY_URL}/health`);',
  '    const ok = res.ok;',
  '    document.getElementById("cluster-status").textContent = ok ? "Online" : "Degraded";',
  '    document.getElementById("cluster-status").className = `badge ${ok ? "ok" : "warn"}`;',
  '    document.querySelectorAll(".status-dot").forEach(d => d.className = `status-dot ${ok ? "green" : "red"}`);',
  '  } catch {',
  '    document.getElementById("cluster-status").textContent = "Offline";',
  '    document.getElementById("cluster-status").className = "badge error";',
  '  }',
  '}',
  '',
  'pollStatus();',
  'setInterval(pollStatus, 5000);'
];

function buildClientScript() {
  const body = CLIENT_SCRIPT_LINES
    .map((line) => (line === '' ? '' : `      ${line}`))
    .join('\n');
  return raw(`\n${body}\n    `);
}

function buildGatewayCard(id, title, endpoint) {
  return el('div', { class: 'card', id },
    el('h2', {}, title),
    el('p', { class: 'endpoint' }, endpoint),
    el('div', { class: 'status-dot' })
  );
}

function buildMetricsRow(cells) {
  return el('tr', {}, cells.map((cell) => el('td', cell.attrs || {}, cell.text)));
}

function buildDocument() {
  const head = el('head', {},
    el('meta', { charset: 'UTF-8' }),
    el('meta', { name: 'viewport', content: 'width=device-width, initial-scale=1.0' }),
    el('title', {}, 'OpenClaw — Gateway Dashboard'),
    el('link', { rel: 'stylesheet', href: 'gateway-styles.css' })
  );

  const header = el('header', {},
    el('h1', {}, 'OpenClaw Cluster'),
    el('span', { id: 'cluster-status', class: 'badge' }, 'Checking...')
  );

  const grid = el('section', { class: 'grid' },
    buildGatewayCard('gw1', 'Gateway 1', 'gateway1.openclaw.internal'),
    buildGatewayCard('gw2', 'Gateway 2', 'gateway2.openclaw.internal')
  );

  const metrics = el('section', { class: 'metrics' },
    el('h2', {}, 'Node Metrics'),
    el('table', {},
      el('thead', {},
        el('tr', {},
          el('th', {}, 'Node'),
          el('th', {}, 'Latency'),
          el('th', {}, 'Requests'),
          el('th', {}, 'Status')
        )
      ),
      el('tbody', { id: 'metrics-body' },
        buildMetricsRow([{ attrs: { colspan: '4' }, text: 'Loading...' }])
      )
    )
  );

  const main = el('main', {}, grid, metrics);

  const body = el('body', {},
    header,
    main,
    el('script', {}, buildClientScript())
  );

  return el('html', { lang: 'en' }, head, body);
}

function main(argv) {
  const target = argv[2] || 'gateway-dashboard.html';
  const html = renderDocument(buildDocument());

  try {
    fs.mkdirSync(path.dirname(path.resolve(target)), { recursive: true });
    fs.writeFileSync(target, html, 'utf8');
  } catch (err) {
    console.error(`Konnte ${target} nicht schreiben: ${err.message}`);
    process.exitCode = 1;
    return;
  }

  console.log(`Dashboard geschrieben nach ${target}`);
}

main(process.argv);
