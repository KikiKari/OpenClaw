<?php
// abstraction-provenance: {"artifact_sha256": "e412a6e8b15fb76a783c985b5ecc5c3f48ccc233515b2f2681cb39f8d5701ebe", "source_sha256": "ed59efd19fa280b88488d50ce98f4213a84c5f833eacd98c7cb448f570c805fe", "target_language": "php"}
// node-monitor.html — portiert nach php
// Quelle: html, OpenClaw@main:examples/node-monitor.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

/**
 * Erzeugt das Dokument node-monitor.html und schreibt es in eine Datei.
 * Aufruf: php node-monitor.php <ausgabedatei>
 */

function h(string $value): string
{
    return htmlspecialchars($value, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
}

/**
 * Rendert einen Knoten des Dokumentbaums.
 * Knoten: ['tag' => string, 'attrs' => array, 'children' => array|string, 'raw' => bool]
 */
function render(array $node): string
{
    static $void = [
        'area' => true, 'base' => true, 'br' => true, 'col' => true,
        'embed' => true, 'hr' => true, 'img' => true, 'input' => true,
        'link' => true, 'meta' => true, 'param' => true, 'source' => true,
        'track' => true, 'wbr' => true,
    ];

    $tag      = $node['tag'];
    $attrs    = $node['attrs'] ?? [];
    $raw      = $node['raw'] ?? false;
    $children = $node['children'] ?? null;

    $html = '<' . $tag;
    foreach ($attrs as $name => $value) {
        if ($value === null) {
            continue;
        }
        $html .= ' ' . $name . '="' . h((string) $value) . '"';
    }
    $html .= '>';

    if (isset($void[$tag])) {
        return $html;
    }

    if (is_array($children)) {
        foreach ($children as $child) {
            $html .= render($child);
        }
    } elseif (is_string($children)) {
        $html .= $raw ? $children : h($children);
    }

    return $html . '</' . $tag . '>';
}

$css = <<<'CSS'
    :root { --bg: #0d1117; --surface: #161b22; --border: #30363d;
            --text: #e6edf3; --green: #3fb950; --red: #f85149; --accent: #58a6ff; }
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body { background: var(--bg); color: var(--text);
           font-family: -apple-system, sans-serif; padding: 1.5rem; }
    h1   { color: var(--accent); margin-bottom: 1rem; font-size: 1.2rem; }
    canvas { display: block; border: 1px solid var(--border);
             border-radius: 8px; background: var(--surface); }
    #log { margin-top: 1rem; height: 140px; overflow-y: auto;
           background: var(--surface); border: 1px solid var(--border);
           border-radius: 8px; padding: .75rem; font-size: .78rem;
           font-family: monospace; color: #8b949e; }
    #log .err { color: var(--red); }
    #log .ok  { color: var(--green); }
CSS;

$js = <<<'JS'
    /* HTML5 Canvas — animated node topology */
    const canvas = document.getElementById("canvas");
    const ctx    = canvas.getContext("2d");
    const log    = document.getElementById("log");
    const GATEWAY_URL = window.OPENCLAW_WS || "ws://localhost:8080/ws";

    const nodes = [
      { id: "GW1", x: 160, y: 110, status: "unknown" },
      { id: "GW2", x: 480, y: 110, status: "unknown" },
      { id: "HUB", x: 320, y:  55, status: "ok"      },
    ];
    const edges = [[0,2],[1,2]];

    let pulse = 0;

    function drawNode(n) {
      const color = n.status === "ok" ? "#3fb950" : n.status === "error" ? "#f85149" : "#8b949e";
      ctx.beginPath();
      ctx.arc(n.x, n.y, 22 + (n.status === "ok" ? Math.sin(pulse) * 3 : 0), 0, Math.PI * 2);
      ctx.strokeStyle = color;
      ctx.lineWidth = 2;
      ctx.stroke();
      ctx.fillStyle = "#161b22";
      ctx.fill();
      ctx.fillStyle = color;
      ctx.font = "bold 11px monospace";
      ctx.textAlign = "center";
      ctx.textBaseline = "middle";
      ctx.fillText(n.id, n.x, n.y);
    }

    function drawEdge(a, b, active) {
      ctx.beginPath();
      ctx.moveTo(nodes[a].x, nodes[a].y);
      ctx.lineTo(nodes[b].x, nodes[b].y);
      ctx.strokeStyle = active ? "#3fb95066" : "#30363d";
      ctx.lineWidth = active ? 2 : 1;
      ctx.setLineDash(active ? [] : [4, 4]);
      ctx.stroke();
      ctx.setLineDash([]);
    }

    function render() {
      ctx.clearRect(0, 0, canvas.width, canvas.height);
      edges.forEach(([a, b]) => drawEdge(a, b, nodes[a].status === "ok" && nodes[b].status === "ok"));
      nodes.forEach(drawNode);
      pulse += 0.07;
      requestAnimationFrame(render);
    }
    render();

    function addLog(msg, type = "") {
      const el = document.createElement("div");
      el.className = type;
      el.textContent = `[${new Date().toLocaleTimeString()}] ${msg}`;
      log.prepend(el);
      if (log.children.length > 60) log.lastChild.remove();
    }

    /* HTML5 WebSocket — real-time gateway events */
    function connectWS() {
      const ws = new WebSocket(GATEWAY_URL);
      ws.onopen  = () => { addLog("WebSocket connected", "ok"); nodes[2].status = "ok"; };
      ws.onclose = () => { addLog("WebSocket closed — retrying in 3s", "err");
                           nodes.forEach(n => n.status = "error");
                           setTimeout(connectWS, 3000); };
      ws.onerror = () => addLog("WebSocket error", "err");
      ws.onmessage = ({ data }) => {
        try {
          const { node, status, latency } = JSON.parse(data);
          const n = nodes.find(n => n.id === node);
          if (n) n.status = status;
          addLog(`${node} — ${status} (${latency}ms)`, status === "ok" ? "ok" : "err");
        } catch { addLog(data); }
      };
    }

    /* HTML5 Server-Sent Events — fallback */
    function connectSSE() {
      const es = new EventSource(GATEWAY_URL.replace("ws","http").replace("/ws","/events"));
      es.onmessage = ({ data }) => addLog(`SSE: ${data}`, "ok");
      es.onerror   = () => addLog("SSE stream error", "err");
    }

    /* HTML5 localStorage — persist last known state */
    window.addEventListener("beforeunload", () =>
      localStorage.setItem("openclaw-nodes", JSON.stringify(nodes)));
    const saved = localStorage.getItem("openclaw-nodes");
    if (saved) JSON.parse(saved).forEach((s, i) => nodes[i].status = s.status);

    "WebSocket" in window ? connectWS() : connectSSE();
JS;

$document = [
    'tag'      => 'html',
    'attrs'    => ['lang' => 'en'],
    'children' => [
        [
            'tag'      => 'head',
            'children' => [
                ['tag' => 'meta', 'attrs' => ['charset' => 'UTF-8']],
                ['tag' => 'meta', 'attrs' => [
                    'name'    => 'viewport',
                    'content' => 'width=device-width, initial-scale=1.0',
                ]],
                ['tag' => 'title', 'children' => 'OpenClaw — Live Node Monitor'],
                ['tag' => 'style', 'raw' => true, 'children' => $css],
            ],
        ],
        [
            'tag'      => 'body',
            'children' => [
                ['tag' => 'h1', 'children' => 'OpenClaw — Live Node Monitor'],
                ['tag' => 'canvas', 'attrs' => [
                    'id'     => 'canvas',
                    'width'  => '640',
                    'height' => '220',
                ]],
                ['tag' => 'div', 'attrs' => ['id' => 'log']],
                ['tag' => 'script', 'raw' => true, 'children' => $js],
            ],
        ],
    ],
];

$html = "<!DOCTYPE html>\n" . render($document) . "\n";

$outFile = $argv[1] ?? null;
if ($outFile === null || $outFile === '') {
    fwrite(STDERR, "Usage: php " . basename(__FILE__) . " <output-file>\n");
    exit(1);
}

$written = @file_put_contents($outFile, $html);
if ($written === false) {
    fwrite(STDERR, "Fehler: konnte '" . $outFile . "' nicht schreiben.\n");
    exit(1);
}

exit(0);
