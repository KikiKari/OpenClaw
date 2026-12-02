#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "1abe9b50069bebcd5864f11235e2cb0a51fecda4a31fadbb7fa25c8e334f9245", "source_sha256": "b57d840ae8f4e93873b629fba6fcf02bb0383bc628d421377cbb58e477d44a7e", "target_language": "shell"}
# build.mjs — portiert nach shell
# Quelle: javascript, OpenClaw@gateway1:.web/build.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Erstelle das dist-Verzeichnis, falls es nicht existiert
mkdir -p dist

# Lese die README.md-Datei ein
readme=$(cat README.md)

# Definiere eine Funktion zum Escapen von HTML-Sonderzeichen
escape() {
    local text="$1"
    # Ersetze & durch &amp;
    text="${text//&/&amp;}"
    # Ersetze < durch &lt;
    text="${text//</&lt;}"
    # Ersetze > durch &gt;
    text="${text//>/&gt;}"
    # Ersetze " durch &quot;
    text="${text//\"/&quot;}"
    # Ersetze ' durch &#39;
    text="${text//\'/&#39;}"
    echo "$text"
}

# Escape den Inhalt der README
escaped_readme=$(escape "$readme")

# Erstelle den HTML-Inhalt
cat > dist/index.html <<EOF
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
  <h2>README</h2><pre>$escaped_readme</pre>
</main></body></html>
EOF
