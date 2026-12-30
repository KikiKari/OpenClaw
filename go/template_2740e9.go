// abstraction-provenance: {"artifact_sha256": "b16896b429a177379a4d91d0a154761c240cc16c820602cbcf9c62ae00f61a20", "source_sha256": "2740e97cee85e0083e80c70f1e4156341b17fda711b7f6f6ed7d93c5e6c2beab", "target_language": "go"}
// template.html — portiert nach go
// Quelle: html, workspace@local:skills/github-clones/openclaw/src/auto-reply/reply/export-html/template.html
// auch in: openclaw-css@local:workspace/skills/github-clones/openclaw/src/auto-reply/reply/export-html/template.html
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"fmt"
	"os"
	"strings"
)

func writeLine(b *strings.Builder, indent int, content string) {
	b.WriteString(strings.Repeat(" ", indent))
	b.WriteString(content)
	b.WriteByte('\n')
}

func writeBlankLine(b *strings.Builder) {
	b.WriteByte('\n')
}

func generateDocument() string {
	var b strings.Builder

	writeLine(&b, 0, "<!doctype html>")
	writeLine(&b, 0, `<html lang="en">`)
	writeLine(&b, 2, "<head>")
	writeLine(&b, 4, `<meta charset="UTF-8" />`)
	writeLine(&b, 4, `<meta name="viewport" content="width=device-width, initial-scale=1.0" />`)
	writeLine(&b, 4, "<title>Session Export</title>")
	writeLine(&b, 4, "<style>")
	writeLine(&b, 6, "{{CSS}}")
	writeLine(&b, 4, "</style>")
	writeLine(&b, 2, "</head>")
	writeLine(&b, 2, "<body>")
	writeLine(&b, 4, `<button id="hamburger" title="Open sidebar">`)
	writeLine(&b, 6, `<svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor" stroke="none">`)
	writeLine(&b, 8, `<circle cx="6" cy="6" r="2.5" />`)
	writeLine(&b, 8, `<circle cx="6" cy="18" r="2.5" />`)
	writeLine(&b, 8, `<circle cx="18" cy="12" r="2.5" />`)
	writeLine(&b, 8, `<rect x="5" y="6" width="2" height="12" />`)
	writeLine(&b, 8, `<path d="M6 12h10c1 0 2 0 2-2V8" />`)
	writeLine(&b, 6, "</svg>")
	writeLine(&b, 4, "</button>")
	writeLine(&b, 4, `<div id="sidebar-overlay"></div>`)
	writeLine(&b, 4, `<div id="app">`)
	writeLine(&b, 6, `<aside id="sidebar">`)
	writeLine(&b, 8, `<div class="sidebar-header">`)
	writeLine(&b, 10, `<div class="sidebar-controls">`)
	writeLine(&b, 12, `<input type="text" class="sidebar-search" id="tree-search" placeholder="Search..." />`)
	writeLine(&b, 10, "</div>")
	writeLine(&b, 10, `<div class="sidebar-filters">`)
	writeLine(&b, 12, `<button class="filter-btn active" data-filter="default" title="Hide settings entries">`)
	writeLine(&b, 14, "Default")
	writeLine(&b, 12, "</button>")
	writeLine(&b, 12, `<button class="filter-btn" data-filter="no-tools" title="Default minus tool results">`)
	writeLine(&b, 14, "No-tools")
	writeLine(&b, 12, "</button>")
	writeLine(&b, 12, `<button class="filter-btn" data-filter="user-only" title="Only user messages">`)
	writeLine(&b, 14, "User")
	writeLine(&b, 12, "</button>")
	writeLine(&b, 12, `<button class="filter-btn" data-filter="labeled-only" title="Only labeled entries">`)
	writeLine(&b, 14, "Labeled")
	writeLine(&b, 12, "</button>")
	writeLine(&b, 12, `<button class="filter-btn" data-filter="all" title="Show everything">All</button>`)
	writeLine(&b, 12, `<button class="sidebar-close" id="sidebar-close" title="Close">✕</button>`)
	writeLine(&b, 10, "</div>")
	writeLine(&b, 8, "</div>")
	writeLine(&b, 8, `<div class="tree-container" id="tree-container"></div>`)
	writeLine(&b, 8, `<div class="tree-status" id="tree-status"></div>`)
	writeLine(&b, 6, "</aside>")
	writeLine(&b, 6, `<main id="content">`)
	writeLine(&b, 8, `<div id="header-container"></div>`)
	writeLine(&b, 8, `<div id="messages"></div>`)
	writeLine(&b, 6, "</main>")
	writeLine(&b, 6, `<div id="image-modal" class="image-modal">`)
	writeLine(&b, 8, `<img id="modal-image" src="" alt="" />`)
	writeLine(&b, 6, "</div>")
	writeLine(&b, 4, "</div>")
	writeBlankLine(&b)
	writeLine(&b, 4, `<script id="session-data" type="application/json">`)
	writeLine(&b, 6, "{{SESSION_DATA}}")
	writeLine(&b, 4, "</script>")
	writeBlankLine(&b)
	writeLine(&b, 4, "<!-- Vendored libraries -->")
	writeLine(&b, 4, "<script>")
	writeLine(&b, 6, "{")
	writeLine(&b, 8, "{")
	writeLine(&b, 10, "MARKED_JS;")
	writeLine(&b, 8, "}")
	writeLine(&b, 6, "}")
	writeLine(&b, 4, "</script>")
	writeBlankLine(&b)
	writeLine(&b, 4, "<!-- highlight.js -->")
	writeLine(&b, 4, "<script>")
	writeLine(&b, 6, "{")
	writeLine(&b, 8, "{")
	writeLine(&b, 10, "HIGHLIGHT_JS;")
	writeLine(&b, 8, "}")
	writeLine(&b, 6, "}")
	writeLine(&b, 4, "</script>")
	writeBlankLine(&b)
	writeLine(&b, 4, "<!-- Main application code -->")
	writeLine(&b, 4, "<script>")
	writeLine(&b, 6, "{")
	writeLine(&b, 8, "{")
	writeLine(&b, 10, "JS;")
	writeLine(&b, 8, "}")
	writeLine(&b, 6, "}")
	writeLine(&b, 4, "</script>")
	writeLine(&b, 2, "</body>")
	writeLine(&b, 0, "</html>")

	return b.String()
}

func main() {
	if len(os.Args) != 2 {
		fmt.Fprintln(os.Stderr, "usage: template <output-file>")
		os.Exit(2)
	}

	if err := os.WriteFile(os.Args[1], []byte(generateDocument()), 0644); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
