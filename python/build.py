#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "014801586484fc0484af815e8a782e0a92a470a5fa80e4dba269c55d447ff01e", "source_sha256": "b57d840ae8f4e93873b629fba6fcf02bb0383bc628d421377cbb58e477d44a7e", "target_language": "python"}
# build.mjs — portiert nach python
# Quelle: javascript, OpenClaw@gateway1:.web/build.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import os
import asyncio
import aiofiles

async def main():
    # Lies die README-Datei ein
    async with aiofiles.open('README.md', 'r', encoding='utf-8') as f:
        readme = await f.read()
    
    # Definiere eine Funktion zum Escapen von HTML-Sonderzeichen
    def escape(text):
        return (text.replace('&', '&amp;')
                .replace('<', '&lt;')
                .replace('>', '&gt;')
                .replace('"', '&quot;')
                .replace("'", '&#39;'))
    
    # Erstelle das HTML-Dokument
    html = f'''<!doctype html>
<html lang="de">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>OpenClaw · Gateway 1</title>
  <style>
    body{{font:16px/1.6 system-ui,sans-serif;background:#0b1422;color:#e9eef7;margin:0}}
    main{{max-width:1000px;margin:auto;padding:2rem}}
    nav{{display:flex;gap:1rem;flex-wrap:wrap}}
    a{{color:#8ee6da}}
    pre{{white-space:pre-wrap;overflow-wrap:anywhere;font:inherit;background:#142238;border:1px solid #304158;border-radius:8px;padding:1.5rem}}
  </style>
</head>
<body><main>
  <h1>OpenClaw · Gateway 1</h1>
  <nav aria-label="Branches">
    <a href="https://github.com/KikiKari/OpenClaw/tree/main">main</a>
    <a href="https://github.com/KikiKari/OpenClaw/tree/gateway1">gateway1</a>
    <a href="https://github.com/KikiKari/OpenClaw/tree/gateway1-abstractions">gateway1-abstractions</a>
  </nav>
  <h2>README</h2><pre>{escape(readme)}</pre>
</main></body></html>'''
    
    # Erstelle das dist-Verzeichnis
    os.makedirs('dist', exist_ok=True)
    
    # Schreibe die HTML-Datei
    async with aiofiles.open('dist/index.html', 'w', encoding='utf-8') as f:
        await f.write(html)

# Führe die Hauptfunktion aus
if __name__ == '__main__':
    asyncio.run(main())
