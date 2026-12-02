#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "3896b3f98138891592c466e106d14b67a6bcb6206fb2e4583cf8d6eb518c3a7c", "source_sha256": "b57d840ae8f4e93873b629fba6fcf02bb0383bc628d421377cbb58e477d44a7e", "target_language": "powershell"}
# build.mjs — portiert nach powershell
# Quelle: javascript, OpenClaw@gateway1:.web/build.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

$readme = Get-Content -Path "README.md" -Raw -Encoding UTF8
$escapedReadme = $readme -replace '&', '&amp;' -replace '<', '&lt;' -replace '>', '&gt;' -replace '"', '&quot;' -replace "'", '&#39;'

$html = @"
<!doctype html>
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
  <h2>README</h2><pre>$escapedReadme</pre>
</main></body></html>
"@

$null = New-Item -ItemType Directory -Path "dist" -Force
Set-Content -Path "dist/index.html" -Value $html -Encoding UTF8
