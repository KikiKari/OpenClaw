#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "ef35a3b7ef340dbfa3d23951412ba77dda88cefe038f7a9c514955500aec6bbb", "source_sha256": "2740e97cee85e0083e80c70f1e4156341b17fda711b7f6f6ed7d93c5e6c2beab", "target_language": "shell"}
# template.html — portiert nach shell
# Quelle: html, workspace@local:skills/github-clones/openclaw/src/auto-reply/reply/export-html/template.html
# auch in: openclaw-css@local:workspace/skills/github-clones/openclaw/src/auto-reply/reply/export-html/template.html
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

if [[ $# -ne 1 ]]; then
  printf 'Usage: %s OUTPUT_FILE\n' "$0" >&2
  exit 2
fi

exec > "$1"

line() {
  printf '%s\n' "$1"
}

emit_head() {
  line '  <head>'
  line '    <meta charset="UTF-8" />'
  line '    <meta name="viewport" content="width=device-width, initial-scale=1.0" />'
  line '    <title>Session Export</title>'
  line '    <style>'
  line '      {{CSS}}'
  line '    </style>'
  line '  </head>'
}

emit_hamburger() {
  line '    <button id="hamburger" title="Open sidebar">'
  line '      <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor" stroke="none">'
  line '        <circle cx="6" cy="6" r="2.5" />'
  line '        <circle cx="6" cy="18" r="2.5" />'
  line '        <circle cx="18" cy="12" r="2.5" />'
  line '        <rect x="5" y="6" width="2" height="12" />'
  line '        <path d="M6 12h10c1 0 2 0 2-2V8" />'
  line '      </svg>'
  line '    </button>'
}

emit_sidebar_filters() {
  line '          <div class="sidebar-filters">'
  line '            <button class="filter-btn active" data-filter="default" title="Hide settings entries">'
  line '              Default'
  line '            </button>'
  line '            <button class="filter-btn" data-filter="no-tools" title="Default minus tool results">'
  line '              No-tools'
  line '            </button>'
  line '            <button class="filter-btn" data-filter="user-only" title="Only user messages">'
  line '              User'
  line '            </button>'
  line '            <button class="filter-btn" data-filter="labeled-only" title="Only labeled entries">'
  line '              Labeled'
  line '            </button>'
  line '            <button class="filter-btn" data-filter="all" title="Show everything">All</button>'
  line '            <button class="sidebar-close" id="sidebar-close" title="Close">✕</button>'
  line '          </div>'
}

emit_sidebar() {
  line '      <aside id="sidebar">'
  line '        <div class="sidebar-header">'
  line '          <div class="sidebar-controls">'
  line '            <input type="text" class="sidebar-search" id="tree-search" placeholder="Search..." />'
  line '          </div>'
  emit_sidebar_filters
  line '        </div>'
  line '        <div class="tree-container" id="tree-container"></div>'
  line '        <div class="tree-status" id="tree-status"></div>'
  line '      </aside>'
}

emit_application() {
  line '  <body>'
  emit_hamburger
  line '    <div id="sidebar-overlay"></div>'
  line '    <div id="app">'
  emit_sidebar
  line '      <main id="content">'
  line '        <div id="header-container"></div>'
  line '        <div id="messages"></div>'
  line '      </main>'
  line '      <div id="image-modal" class="image-modal">'
  line '        <img id="modal-image" src="" alt="" />'
  line '      </div>'
  line '    </div>'
  line ''
  line '    <script id="session-data" type="application/json">'
  line '      {{SESSION_DATA}}'
  line '    </script>'
}

emit_script_block() {
  local name="$1"

  line ''
  line '    <!-- Vendored libraries -->'
  if [[ "$name" == "MARKED_JS" ]]; then
    line '    <script>'
    line '      {'
    line '        {'
    line '          MARKED_JS;'
    line '        }'
    line '      }'
    line '    </script>'
    return
  fi

  line '    <!-- highlight.js -->'
  if [[ "$name" == "HIGHLIGHT_JS" ]]; then
    line '    <script>'
    line '      {'
    line '        {'
    line '          HIGHLIGHT_JS;'
    line '        }'
    line '      }'
    line '    </script>'
    return
  fi

  line '    <!-- Main application code -->'
  line '    <script>'
  line '      {'
  line '        {'
  line '          JS;'
  line '        }'
  line '      }'
  line '    </script>'
}

line '<!doctype html>'
line '<html lang="en">'
emit_head
emit_application
line ''
line '    <!-- Vendored libraries -->'
line '    <script>'
line '      {'
line '        {'
line '          MARKED_JS;'
line '        }'
line '      }'
line '    </script>'
line ''
line '    <!-- highlight.js -->'
line '    <script>'
line '      {'
line '        {'
line '          HIGHLIGHT_JS;'
line '        }'
line '      }'
line '    </script>'
line ''
line '    <!-- Main application code -->'
line '    <script>'
line '      {'
line '        {'
line '          JS;'
line '        }'
line '      }'
line '    </script>'
line '  </body>'
line '</html>'
