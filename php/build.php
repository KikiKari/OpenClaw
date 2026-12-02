<?php
// abstraction-provenance: {"artifact_sha256": "36f4b3a88eeb56555f10fdad2ec0a184d5ffa870734a340fddc345ab3dd13679", "source_sha256": "b57d840ae8f4e93873b629fba6fcf02bb0383bc628d421377cbb58e477d44a7e", "target_language": "php"}
// build.mjs — portiert nach php
// Quelle: javascript, OpenClaw@gateway1:.web/build.mjs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
function escape($text) {
    return htmlspecialchars($text, ENT_QUOTES | ENT_HTML5, 'UTF-8');
}

$readme = file_get_contents('README.md');

$html = '<!doctype html>
<html lang="de">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>OpenClaw · Gateway 1</title>
  <style>
    body{font:16px/1.6 system-ui,sans-serif;background:#0b1422;color:#e9eef7;margin:0}
    main{max-width:1000px;margin:auto;padding:2rem}
    nav{display:flex;gap:1rem;flex-wrap:wrap}
    a{color:#8ee6da}
    pre{white-space:pre-wrap;overflow-wrap:anywhere;font:inherit;background:#142238;border:1px solid #304158;border-radius:8px;padding:1.5rem}
  </style>
</head>
<body><main>
  <h1>OpenClaw · Gateway 1</h1>
  <nav aria-label="Branches">
    <a href="https://github.com/KikiKari/OpenClaw/tree/main">main</a>
    <a href="https://github.com/KikiKari/OpenClaw/tree/gateway1">gateway1</a>
    <a href="https://github.com/KikiKari/OpenClaw/tree/gateway1-abstractions">gateway1-abstractions</a>
  </nav>
  <h2>README</h2><pre>' . escape($readme) . '</pre>
</main></body></html>';

if (!is_dir('dist')) {
    mkdir('dist', 0777, true);
}

file_put_contents('dist/index.html', $html);

?>
