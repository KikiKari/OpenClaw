#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "1e3777336302c9cf4ba8e484f53b64089d15b54e7269adf76979219f48b2fbf0", "source_sha256": "735fe4b2c74b10f265f715cd4e85d574f46a7132d2e592703b5e712888470105", "target_language": "shell"}
# index.html — portiert nach shell
# Quelle: html, OpenClaw@main:index.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Usage: ./index.sh <output-file>
if [[ $# -ne 1 ]]; then
  printf 'Usage: %s <output-file>\n' "${0##*/}" >&2
  exit 1
fi

outfile=$1

emit_doctype() {
  printf '%s\n' '<!DOCTYPE html>'
}

emit_html_open() {
  printf '%s\n' '<html lang="de">'
}

emit_head() {
  cat <<'HTML'
  <head>
    <meta charset="utf-8" />
    <link rel="icon" href="/favicon.ico" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <meta name="theme-color" content="#0b1020" />
    <meta
      name="description"
      content="OpenClaw Startseite für Repository, Dokumentation und Frontend-Branch."
    />
    <link rel="apple-touch-icon" href="/logo192.png" />
    <!--
      manifest.json provides metadata used when your web app is installed on a
      user's mobile device or desktop. See https://developers.google.com/web/fundamentals/web-app-manifest/
    -->
    <link rel="manifest" href="/manifest.json" />
    <title>OpenClaw</title>
  </head>
HTML
}

emit_body() {
  cat <<'HTML'
  <body>
    <noscript>You need to enable JavaScript to run this app.</noscript>
    <div id="root"></div>
    <!--
      This HTML file is a template.
      If you open it directly in the browser, you will see an empty page.

      You can add webfonts, meta tags, or analytics to this file.
      The build step will place the bundled scripts into the <body> tag.

      To begin the development, run `npm start` or `yarn start`.
      To create a production bundle, use `npm run build` or `yarn build`.
    -->
  </body>
HTML
}

emit_script() {
  printf '%s\n' '  <script type="module" src="/src/index.jsx"></script>'
}

emit_html_close() {
  printf '%s\n' '</html>'
}

render_document() {
  emit_doctype
  emit_html_open
  emit_head
  emit_body
  emit_script
  emit_html_close
}

render_document >"$outfile"
