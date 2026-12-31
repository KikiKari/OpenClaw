#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "fea72fff7f71e7aebc04f39f3f42812d93a1b36d75ea1666c5d31a5ac6ba6503", "source_sha256": "2740e97cee85e0083e80c70f1e4156341b17fda711b7f6f6ed7d93c5e6c2beab", "target_language": "javascript"}
// template.html — portiert nach javascript
// Quelle: html, Manager: template.html
// Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

const fs = require('fs');

/**
 * Erzeugt die vollständige HTML-Struktur basierend auf dem Template und schreibt sie in die angegebene Datei.
 * @param {string} cssContent Inhalt für das CSS.
 * @param {string} sessionDataContent JSON-Daten für die Sitzung.
 * @param {string} markedJsContent Inhalt für die Marked.js Bibliothek.
 * @param {string} highlightJsContent Inhalt für highlight.js.
 * @param {string} jsContent Inhalt für den Hauptanwendungscode.
 * @param {string} outputPath Pfad zur Ausgabedatei.
 */
function generateHtmlFile(cssContent, sessionDataContent, markedJsContent, highlightJsContent, jsContent, outputPath) {
    // Das HTML-Template wird als JavaScript Template Literal definiert.
    const htmlTemplate = `<!doctype html>
<html lang="en">
  <head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0" />
    <title>Session Export</title>
    <style>
      ${cssContent}
    </style>
  </head>
  <body class="template-body">
    <button id="hamburger" title="Open sidebar">
      <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor" stroke="none">
        <circle cx="6" cy="6" r="2.5" />
        <circle cx="6" cy="18" r="2.5" />
        <circle cx="18" cy="12" r="2.5" />
        <rect x="5" y="6" width="2" height="12" />
        <path d="M6 12h10c1 0 2 0 2-2V8" />
      </svg>
    </button>
    <div id="sidebar-overlay"></div>
    <div id="app">
      <aside id="sidebar">
        <div class="sidebar-header">
          <div class="sidebar-controls">
            <input type="text" class="sidebar-search" id="tree-search" placeholder="Search..." />
          </div>
          <div class="sidebar-filters">
            <button class="filter-btn active" data-filter="default" title="Hide settings entries">
              Default
            </button>
            <button class="filter-btn" data-filter="no-tools" title="Default minus tool results">
              No-tools
            </button>
            <button class="filter-btn" data-filter="user-only" title="Only user messages">
              User
            </button>
            <button class="filter-btn" data-filter="labeled-only" title="Only labeled entries">
              Labeled
            </button>
            <button class="filter-btn" data-filter="all" title="Show everything">All</button>
            <button class="sidebar-close" id="sidebar-close" title="Close">✕</button>
          </div>
        </div>
        <div class="tree-container" id="tree-container"></div>
        <div class="tree-status" id="tree-status"></div>
      </aside>
      <main id="content">
        <div id="header-container"></div>
        <div id="messages"></div>
      </main>
      <div id="image-modal" class="image-modal">
        <img id="modal-image" src="" alt="" />
      </div>
    </div>

    <script id="session-data" type="application/json">
      ${sessionDataContent}
    </script>

    <!-- Vendored libraries -->
    <script>
      {
        ${markedJsContent}
      }
    </script>

    <!-- highlight.js -->
    <script>
      {
        ${highlightJsContent}
      }
    </script>

    <!-- Main application code -->
    <script>
      {
        ${jsContent}
      }
    </script>
  </body>
</html>`;

    try {
        fs.writeFileSync(outputPath, htmlTemplate, 'utf8');
        console.log(`HTML-Datei erfolgreich nach ${outputPath} geschrieben.`);
    } catch (error) {
        console.error("Fehler beim Schreiben der Datei:", error);
    }
}

// --- Hauptprogramm ---

// Überprüfen, ob der Pfad als Argument übergeben wurde
const outputPath = process.argv[2];

if (!outputPath) {
    console.error("Fehler: Bitte geben Sie den Zielpfad als Argument an.");
    console.log("Verwendung: node scriptname.js <output_file_path.html>");
    process.exit(1);
}

// --- MOCK-DATEN FÜR DEMOZWECKE ---
// In einer realen Anwendung würden diese Inhalte aus Dateien gelesen oder dynamisch generiert.
const mockCss = `
body { font-family: sans-serif; margin: 0; padding: 0; }
#app { display: flex; height: 100vh; }
#sidebar { width: 300px; padding: 20px; border-right: 1px solid #ccc; }
#content { flex-grow: 1; padding: 20px; }
/* Weitere Stile hier */
`;

const mockSessionData = JSON.stringify({
    "session_id": "abc-123",
    "messages": [
        {"role": "user", "content": "Hello world"},
        {"role": "assistant", "content": "How can I help you today?"}
    ]
}, null, 2);

const mockMarkedJs = `
// Marked.js Library Content
const marked = { parse: (text) => \`<h1>Parsed Content</h1>\`, options: {} };
`;

const mockHighlightJs = `
// highlight.js Library Content
const hljs = { highlight: (code, lang) => \`<code>\${code}</code>\` };
`;

const mockJs = `
// Main application code
document.addEventListener('DOMContentLoaded', () => {
    console.log("Application initialized.");
    // Hier würde die Logik zur Verarbeitung der Session Data und zum Rendern der UI stehen.
});
`;
// -----------------------------------

// Generierung und Schreiben der Datei
generateHtmlFile(
    mockCss,
    mockSessionData,
    mockMarkedJs,
    mockHighlightJs,
    mockJs,
    outputPath
);
