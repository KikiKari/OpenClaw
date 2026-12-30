// abstraction-provenance: {"artifact_sha256": "83d6f31b9f25491b8f50f423431c3a70c48c4956d723e8fae5f754cc1307aedb", "source_sha256": "1a6f547024d44aa1c6ef7cfac921644043b72e7b828735a3abcdb0a2832faa79", "target_language": "go"}
// text.css — portiert nach go
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat/text.css
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"fmt"
	"os"
	"strings"
)

type Declaration struct {
	Property string
	Value    string
}

type Node struct {
	Comment      string
	Selector     string
	Declarations []Declaration
	Media        string
	Children     []Node
}

func rule(selector string, declarations ...Declaration) Node {
	return Node{Selector: selector, Declarations: declarations}
}

func decl(property, value string) Declaration {
	return Declaration{Property: property, Value: value}
}

func render(nodes []Node, level int) string {
	var b strings.Builder
	indent := strings.Repeat("  ", level)

	for i, node := range nodes {
		if i > 0 {
			b.WriteByte('\n')
		}

		switch {
		case node.Comment != "":
			for _, line := range strings.Split(node.Comment, "\n") {
				b.WriteString(indent)
				b.WriteString(line)
				b.WriteByte('\n')
			}

		case node.Media != "":
			b.WriteString(indent)
			b.WriteString("@media ")
			b.WriteString(node.Media)
			b.WriteString(" {\n")
			b.WriteString(render(node.Children, level+1))
			b.WriteString(indent)
			b.WriteString("}\n")

		default:
			b.WriteString(indent)
			b.WriteString(node.Selector)
			b.WriteString(" {\n")
			for _, declaration := range node.Declarations {
				b.WriteString(indent)
				b.WriteString("  ")
				b.WriteString(declaration.Property)
				b.WriteString(": ")
				b.WriteString(declaration.Value)
				b.WriteString(";\n")
			}
			b.WriteString(indent)
			b.WriteString("}\n")
		}
	}

	return b.String()
}

func main() {
	if len(os.Args) != 2 {
		fmt.Fprintln(os.Stderr, "usage: text-css <output-file>")
		os.Exit(2)
	}

	document := []Node{
		{Comment: "/* =============================================\n   CHAT TEXT STYLING\n   ============================================= */"},
		rule(".chat-thinking",
			decl("margin-bottom", "10px"),
			decl("padding", "10px 12px"),
			decl("border-radius", "var(--radius-md)"),
			decl("border", "1px dashed rgba(255, 255, 255, 0.18)"),
			decl("background", "rgba(255, 255, 255, 0.04)"),
			decl("color", "var(--muted)"),
			decl("font-size", "12px"),
			decl("line-height", "1.4"),
		),
		rule(`:root[data-theme-mode="light"] .chat-thinking`,
			decl("border-color", "rgba(16, 24, 40, 0.25)"),
			decl("background", "rgba(16, 24, 40, 0.04)"),
		),
		rule(".chat-text",
			decl("font-size", "14px"),
			decl("line-height", "1.5"),
			decl("word-wrap", "break-word"),
			decl("overflow-wrap", "break-word"),
		),
		rule(".chat-text :where(p, ul, ol, pre, blockquote, table)",
			decl("margin", "0"),
		),
		rule(".chat-text :where(p + p, p + ul, p + ol, p + pre, p + blockquote)",
			decl("margin-top", "0.75em"),
		),
		rule(".chat-text :where(ul, ol)",
			decl("padding-left", "1.5em"),
		),
		rule(".chat-text :where(li + li)",
			decl("margin-top", "0.25em"),
		),
		rule(".chat-text :where(a)",
			decl("color", "var(--accent)"),
			decl("text-decoration", "underline"),
			decl("text-underline-offset", "2px"),
		),
		rule(".chat-text :where(a:hover)",
			decl("opacity", "0.8"),
		),
		rule(".chat-text :where(code)",
			decl("font-family", "var(--mono)"),
			decl("font-size", "0.9em"),
		),
		rule(".chat-text :where(.markdown-inline-image)",
			decl("display", "block"),
			decl("max-width", "min(100%, 420px)"),
			decl("max-height", "320px"),
			decl("width", "auto"),
			decl("height", "auto"),
			decl("margin-top", "0.75em"),
			decl("border", "1px solid var(--border)"),
			decl("border-radius", "var(--radius-md)"),
			decl("background", "color-mix(in srgb, var(--secondary) 70%, transparent)"),
			decl("object-fit", "contain"),
		),
		rule(".chat-text :where(:not(pre) > code)",
			decl("background", "rgba(0, 0, 0, 0.15)"),
			decl("padding", "0.15em 0.4em"),
			decl("border-radius", "var(--radius-sm)"),
			decl("overflow-wrap", "normal"),
			decl("word-break", "keep-all"),
		),
		rule(".chat-text :where(pre)",
			decl("background", "rgba(0, 0, 0, 0.15)"),
			decl("border-radius", "var(--radius-sm)"),
			decl("padding", "10px 12px"),
			decl("overflow-x", "auto"),
		),
		rule(".chat-text :where(pre code)",
			decl("background", "none"),
			decl("padding", "0"),
		),
		rule(".chat-text :where(blockquote)",
			decl("border-left", "3px solid var(--border-strong)"),
			decl("padding-left", "12px"),
			decl("margin-left", "0"),
			decl("color", "var(--muted)"),
			decl("background", "rgba(255, 255, 255, 0.02)"),
			decl("padding", "8px 12px"),
			decl("border-radius", "0 var(--radius-sm) var(--radius-sm) 0"),
		),
		rule(".chat-text :where(blockquote blockquote)",
			decl("margin-top", "8px"),
			decl("border-left-color", "var(--border-hover)"),
			decl("background", "rgba(255, 255, 255, 0.03)"),
		),
		rule(".chat-text :where(blockquote blockquote blockquote)",
			decl("border-left-color", "var(--muted-strong)"),
			decl("background", "rgba(255, 255, 255, 0.04)"),
		),
		rule(`:root[data-theme-mode="light"] .chat-text :where(blockquote)`,
			decl("background", "rgba(0, 0, 0, 0.03)"),
		),
		rule(`:root[data-theme-mode="light"] .chat-text :where(blockquote blockquote)`,
			decl("background", "rgba(0, 0, 0, 0.05)"),
		),
		rule(`:root[data-theme-mode="light"] .chat-text :where(blockquote blockquote blockquote)`,
			decl("background", "rgba(0, 0, 0, 0.04)"),
		),
		rule(`:root[data-theme-mode="light"] .chat-text :where(:not(pre) > code)`,
			decl("background", "rgba(0, 0, 0, 0.08)"),
			decl("border", "1px solid rgba(0, 0, 0, 0.1)"),
		),
		rule(`:root[data-theme-mode="light"] .chat-text :where(pre)`,
			decl("background", "rgba(0, 0, 0, 0.05)"),
			decl("border", "1px solid rgba(0, 0, 0, 0.1)"),
		),
		rule(".chat-text :where(hr)",
			decl("border", "none"),
			decl("border-top", "1px solid var(--border)"),
			decl("margin", "1em 0"),
		),
		{Comment: "/* =============================================\n   RTL (Right-to-Left) SUPPORT\n   ============================================= */"},
		rule(`.chat-text[dir="rtl"]`,
			decl("text-align", "right"),
		),
		rule(`.chat-text[dir="rtl"] :where(ul, ol)`,
			decl("padding-left", "0"),
			decl("padding-right", "1.5em"),
		),
		rule(`.chat-text[dir="rtl"] :where(blockquote)`,
			decl("border-left", "none"),
			decl("border-right", "3px solid var(--border)"),
			decl("padding-left", "0"),
			decl("padding-right", "1em"),
		),
		{
			Media: "(max-width: 640px)",
			Children: []Node{
				rule(".chat-text :where(pre)",
					decl("padding", "8px 10px"),
					decl("font-size", "12px"),
					decl("border-radius", "var(--radius-sm)"),
				),
				rule(".chat-text :where(.markdown-inline-image)",
					decl("max-width", "100%"),
					decl("max-height", "240px"),
				),
				rule(".chat-text :where(blockquote)",
					decl("padding", "6px 10px"),
				),
			},
		},
	}

	if err := os.WriteFile(os.Args[1], []byte(render(document, 0)), 0644); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
