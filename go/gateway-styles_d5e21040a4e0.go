// abstraction-provenance: {"artifact_sha256": "35ef61bcbef99c0d664cd17021971d66df160effbf9c0205e70c3d0d72014f43", "source_sha256": "47d390b58fc734629c213c66e58cb7f0c68bbd896bac294215d12289e5e21c07", "target_language": "go"}
// gateway-styles.css — portiert nach go
// Quelle: css, OpenClaw@main:examples/gateway-styles.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"flag"
	"fmt"
	"os"
	"strings"
)

// decl ist eine einzelne CSS-Deklaration (Eigenschaft: Wert).
type decl struct {
	prop string
	val  string
}

// node ist ein Element des Stylesheets.
type node interface {
	render(w *strings.Builder)
}

// comment ist ein CSS-Kommentar.
type comment string

func (c comment) render(w *strings.Builder) {
	w.WriteString("/* ")
	w.WriteString(string(c))
	w.WriteString(" */\n")
}

// rule ist ein CSS-Regelsatz.
type rule struct {
	selector string
	decls    []decl
	compact  bool // einzeilig ausgeben
	tight    bool // keine Leerzeile zum naechsten Element
}

func (r rule) render(w *strings.Builder) {
	if r.compact {
		w.WriteString(r.selector)
		w.WriteString(" {")
		for i, d := range r.decls {
			if i > 0 {
				w.WriteString(" ")
			}
			w.WriteString(d.prop)
			w.WriteString(": ")
			w.WriteString(d.val)
			w.WriteString(";")
		}
		w.WriteString(" }\n")
		return
	}
	w.WriteString(r.selector)
	w.WriteString(" {\n")
	for _, d := range r.decls {
		w.WriteString("  ")
		w.WriteString(d.prop)
		w.WriteString(": ")
		w.WriteString(d.val)
		w.WriteString(";\n")
	}
	w.WriteString("}\n")
}

// stylesheet baut das Dokument als geordnete Folge von Knoten auf.
func stylesheet() []node {
	return []node{
		comment("OpenClaw Gateway Dashboard"),

		rule{
			selector: "*, *::before, *::after",
			compact:  true,
			decls: []decl{
				{"box-sizing", "border-box"},
				{"margin", "0"},
				{"padding", "0"},
			},
		},

		rule{
			selector: ":root",
			decls: []decl{
				{"--bg", "#0d1117"},
				{"--surface", "#161b22"},
				{"--border", "#30363d"},
				{"--text", "#e6edf3"},
				{"--muted", "#8b949e"},
				{"--green", "#3fb950"},
				{"--yellow", "#d29922"},
				{"--red", "#f85149"},
				{"--accent", "#58a6ff"},
			},
		},

		rule{
			selector: "body",
			decls: []decl{
				{"background", "var(--bg)"},
				{"color", "var(--text)"},
				{"font-family", `-apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif`},
				{"min-height", "100vh"},
			},
		},

		rule{
			selector: "header",
			decls: []decl{
				{"display", "flex"},
				{"align-items", "center"},
				{"gap", "1rem"},
				{"padding", "1.25rem 2rem"},
				{"border-bottom", "1px solid var(--border)"},
				{"background", "var(--surface)"},
			},
		},

		rule{
			selector: "header h1",
			compact:  true,
			decls: []decl{
				{"font-size", "1.25rem"},
				{"color", "var(--accent)"},
			},
		},

		rule{
			selector: ".badge",
			tight:    true,
			decls: []decl{
				{"padding", ".25rem .75rem"},
				{"border-radius", "999px"},
				{"font-size", ".75rem"},
				{"font-weight", "600"},
				{"background", "var(--border)"},
				{"color", "var(--muted)"},
			},
		},
		rule{
			selector: ".badge.ok",
			compact:  true,
			tight:    true,
			decls: []decl{
				{"background", "#1a3a2a"},
				{"color", "var(--green)"},
			},
		},
		rule{
			selector: ".badge.warn",
			compact:  true,
			tight:    true,
			decls: []decl{
				{"background", "#3a2e0a"},
				{"color", "var(--yellow)"},
			},
		},
		rule{
			selector: ".badge.error",
			compact:  true,
			decls: []decl{
				{"background", "#3a1010"},
				{"color", "var(--red)"},
			},
		},

		rule{
			selector: "main",
			compact:  true,
			decls: []decl{
				{"padding", "2rem"},
				{"max-width", "960px"},
				{"margin", "0 auto"},
			},
		},

		rule{
			selector: ".grid",
			decls: []decl{
				{"display", "grid"},
				{"grid-template-columns", "repeat(auto-fit, minmax(260px, 1fr))"},
				{"gap", "1rem"},
				{"margin-bottom", "2rem"},
			},
		},

		rule{
			selector: ".card",
			decls: []decl{
				{"background", "var(--surface)"},
				{"border", "1px solid var(--border)"},
				{"border-radius", "8px"},
				{"padding", "1.25rem"},
				{"position", "relative"},
			},
		},

		rule{
			selector: ".card h2",
			compact:  true,
			tight:    true,
			decls: []decl{
				{"font-size", "1rem"},
				{"margin-bottom", ".25rem"},
			},
		},
		rule{
			selector: ".card .endpoint",
			compact:  true,
			decls: []decl{
				{"font-size", ".8rem"},
				{"color", "var(--muted)"},
			},
		},

		rule{
			selector: ".status-dot",
			tight:    true,
			decls: []decl{
				{"position", "absolute"},
				{"top", "1.25rem"},
				{"right", "1.25rem"},
				{"width", "10px"},
				{"height", "10px"},
				{"border-radius", "50%"},
				{"background", "var(--border)"},
			},
		},
		rule{
			selector: ".status-dot.green",
			compact:  true,
			tight:    true,
			decls: []decl{
				{"background", "var(--green)"},
				{"box-shadow", "0 0 6px var(--green)"},
			},
		},
		rule{
			selector: ".status-dot.red",
			compact:  true,
			decls: []decl{
				{"background", "var(--red)"},
				{"box-shadow", "0 0 6px var(--red)"},
			},
		},

		rule{
			selector: ".metrics h2",
			compact:  true,
			decls: []decl{
				{"font-size", "1rem"},
				{"margin-bottom", "1rem"},
			},
		},

		rule{
			selector: "table",
			tight:    true,
			decls: []decl{
				{"width", "100%"},
				{"border-collapse", "collapse"},
				{"font-size", ".875rem"},
			},
		},
		rule{
			selector: "th, td",
			tight:    true,
			decls: []decl{
				{"padding", ".625rem 1rem"},
				{"text-align", "left"},
				{"border-bottom", "1px solid var(--border)"},
			},
		},
		rule{
			selector: "th",
			compact:  true,
			tight:    true,
			decls: []decl{
				{"color", "var(--muted)"},
				{"font-weight", "500"},
			},
		},
		rule{
			selector: "tr:last-child td",
			compact:  true,
			decls: []decl{
				{"border-bottom", "none"},
			},
		},
	}
}

// render serialisiert die Knotenfolge zu CSS-Text.
func render(nodes []node) string {
	var b strings.Builder
	for i, n := range nodes {
		n.render(&b)
		if i == len(nodes)-1 {
			break
		}
		if r, ok := n.(rule); ok && r.tight {
			continue
		}
		b.WriteString("\n")
	}
	return b.String()
}

func main() {
	out := flag.String("o", "gateway-styles.css", "Zieldatei fuer das erzeugte Stylesheet")
	flag.Parse()

	path := *out
	if flag.NArg() > 0 {
		path = flag.Arg(0)
	}

	css := render(stylesheet())
	if err := os.WriteFile(path, []byte(css), 0o644); err != nil {
		fmt.Fprintf(os.Stderr, "Fehler beim Schreiben von %s: %v\n", path, err)
		os.Exit(1)
	}
}
