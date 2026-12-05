<?php
// abstraction-provenance: {"artifact_sha256": "61dcdb6237cf645bf7376ca8b81205ac631082a454cf7344aec784d687f8819e", "source_sha256": "ea0eb33b2baa2fe609d171d70b4b6f712df52229f647c3ac02833fc01d629d35", "target_language": "php"}
// gateway-dashboard.html — portiert nach php
// Quelle: html, OpenClaw@main:examples/gateway-dashboard.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

/**
 * Erzeugt das Gateway-Dashboard als HTML-Dokument und schreibt es in eine Datei.
 *
 * Aufruf (CLI):  php gateway-dashboard.php [zieldatei]
 * Aufruf (Web):  gateway-dashboard.php?out=zieldatei
 */

const VOID_TAGS = ['meta', 'link', 'br', 'hr', 'img', 'input'];

/** Erzeugt einen Elementknoten. */
function el(string $tag, array $attrs = [], array $children = []): array
{
    return ['tag' => $tag, 'attrs' => $attrs, 'children' => $children];
}

/** Erzeugt einen Textknoten (wird maskiert ausgegeben). */
function txt(string $text): array
{
    return ['text' => $text];
}

/** Erzeugt einen Rohknoten (wird unveraendert ausgegeben, z. B. fuer Skripte). */
function raw(string $text): array
{
    return ['raw' => $text];
}

function esc(string $value): string
{
    return htmlspecialchars($value, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
}

/** Serialisiert einen Knotenbaum zu HTML. */
function renderNode(array $node, int $depth = 0): string
{
    $pad = str_repeat('  ', $depth);

    if (isset($node['raw'])) {
        $lines = explode("\n", $node['raw']);
        $out = [];
        foreach ($lines as $line) {
            $out[] = $line === '' ? '' : $pad . $line;
        }
        return implode("\n", $out);
    }

    if (isset($node['text'])) {
        return $pad . esc($node['text']);
    }

    $tag = $node['tag'];
    $open = '<' . $tag;
    foreach ($node['attrs'] as $name => $value) {
        $open .= ' ' . $name . '="' . esc((string) $value) . '"';
    }
    $open .= '>';

    if (in_array($tag, VOID_TAGS, true)) {
        return $pad . $open;
    }

    $children = $node['children'];
    if ($children === []) {
        return $pad . $open . '</' . $tag . '>';
    }

    $onlyText = true;
    foreach ($children as $child) {
        if (!isset($child['text'])) {
            $onlyText = false;
            break;
        }
    }
    if ($onlyText) {
        $inner = '';
        foreach ($children as $child) {
            $inner .= esc($child['text']);
        }
        return $pad . $open . $inner . '</' . $tag . '>';
    }

    $out = $pad . $open . "\n";
    foreach ($children as $child) {
        $out .= renderNode($child, $depth + 1) . "\n";
    }
    $out .= $pad . '</' . $tag . '>';
    return $out;
}

$script = <<<'JS'
const GATEWAY_URL = window.OPENCLAW_URL || "http://localhost:8080";

async function pollStatus() {
  try {
    const res = await fetch(`${GATEWAY_URL}/health`);
    const ok = res.ok;
    document.getElementById("cluster-status").textContent = ok ? "Online" : "Degraded";
    document.getElementById("cluster-status").className = `badge ${ok ? "ok" : "warn"}`;
    document.querySelectorAll(".status-dot").forEach(d => d.className = `status-dot ${ok ? "green" : "red"}`);
  } catch {
    document.getElementById("cluster-status").textContent = "Offline";
    document.getElementById("cluster-status").className = "badge error";
  }
}

pollStatus();
setInterval(pollStatus, 5000);
JS;

$document = el('html', ['lang' => 'en'], [
    el('head', [], [
        el('meta', ['charset' => 'UTF-8']),
        el('meta', ['name' => 'viewport', 'content' => 'width=device-width, initial-scale=1.0']),
        el('title', [], [txt('OpenClaw — Gateway Dashboard')]),
        el('link', ['rel' => 'stylesheet', 'href' => 'gateway-styles.css']),
    ]),
    el('body', [], [
        el('header', [], [
            el('h1', [], [txt('OpenClaw Cluster')]),
            el('span', ['id' => 'cluster-status', 'class' => 'badge'], [txt('Checking...')]),
        ]),
        el('main', [], [
            el('section', ['class' => 'grid'], [
                el('div', ['class' => 'card', 'id' => 'gw1'], [
                    el('h2', [], [txt('Gateway 1')]),
                    el('p', ['class' => 'endpoint'], [txt('gateway1.openclaw.internal')]),
                    el('div', ['class' => 'status-dot']),
                ]),
                el('div', ['class' => 'card', 'id' => 'gw2'], [
                    el('h2', [], [txt('Gateway 2')]),
                    el('p', ['class' => 'endpoint'], [txt('gateway2.openclaw.internal')]),
                    el('div', ['class' => 'status-dot']),
                ]),
            ]),
            el('section', ['class' => 'metrics'], [
                el('h2', [], [txt('Node Metrics')]),
                el('table', [], [
                    el('thead', [], [
                        el('tr', [], [
                            el('th', [], [txt('Node')]),
                            el('th', [], [txt('Latency')]),
                            el('th', [], [txt('Requests')]),
                            el('th', [], [txt('Status')]),
                        ]),
                    ]),
                    el('tbody', ['id' => 'metrics-body'], [
                        el('tr', [], [
                            el('td', ['colspan' => '4'], [txt('Loading...')]),
                        ]),
                    ]),
                ]),
            ]),
        ]),
        el('script', [], [raw($script)]),
    ]),
]);

$html = "<!DOCTYPE html>\n" . renderNode($document) . "\n";

if (PHP_SAPI === 'cli') {
    $target = $argv[1] ?? 'gateway-dashboard.html';
} else {
    $target = $_GET['out'] ?? 'gateway-dashboard.html';
}

if (!is_string($target) || $target === '') {
    fwrite(STDERR, "Ungueltiger Zieldateiname.\n");
    exit(1);
}

$written = @file_put_contents($target, $html, LOCK_EX);
if ($written === false) {
    fwrite(STDERR, "Konnte Datei nicht schreiben: {$target}\n");
    exit(1);
}

if (PHP_SAPI === 'cli') {
    fwrite(STDOUT, $target . "\n");
}
