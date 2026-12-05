// abstraction-provenance: {"artifact_sha256": "4a147e8faf77ac1b680e699cae422edb14ab90a3724b62d820e0022c1c824acf", "source_sha256": "ea0eb33b2baa2fe609d171d70b4b6f712df52229f647c3ac02833fc01d629d35", "target_language": "go"}
// gateway-dashboard.html — portiert nach go
// Quelle: html, OpenClaw@main:examples/gateway-dashboard.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"fmt"
	"os"
	"strings"
)

type attr struct {
	name  string
	value string
}

type node struct {
	tag      string
	attrs    []attr
	children []*node
	text     string
	raw      bool
}

func el(tag string, attrs []attr, children ...*node) *node {
	return &node{tag: tag, attrs: attrs, children: children}
}

func textEl(tag string, attrs []attr, text string) *node {
	return &node{tag: tag, attrs: attrs, text: text}
}

func rawEl(tag string, attrs []attr, text string) *node {
	return &node{tag: tag, attrs: attrs, text: text, raw: true}
}

var voidTags = map[string]bool{
	"meta":  true,
	"link":  true,
	"br":    true,
	"hr":    true,
	"img":   true,
	"input": true,
}

func render(n *node, indent int, b *strings.Builder) {
	pad := strings.Repeat("  ", indent)
	b.WriteString(pad)
	b.WriteString("<")
	b.WriteString(n.tag)
	for _, a := range n.attrs {
		b.WriteString(" ")
		b.WriteString(a.name)
		b.WriteString("=\"")
		b.WriteString(a.value)
		b.WriteString("\"")
	}
	if voidTags[n.tag] {
		b.WriteString(">\n")
		return
	}
	b.WriteString(">")
	if n.raw {
		b.WriteString("\n")
		b.WriteString(n.text)
		if !strings.HasSuffix(n.text, "\n") {
			b.WriteString("\n")
		}
		b.WriteString(pad)
		b.WriteString("</")
		b.WriteString(n.tag)
		b.WriteString(">\n")
		return
	}
	if len(n.children) == 0 {
		b.WriteString(n.text)
		b.WriteString("</")
		b.WriteString(n.tag)
		b.WriteString(">\n")
		return
	}
	b.WriteString("\n")
	for _, c := range n.children {
		render(c, indent+1, b)
	}
	b.WriteString(pad)
	b.WriteString("</")
	b.WriteString(n.tag)
	b.WriteString(">\n")
}

func scriptText() string {
	lines := []string{
		"    const GATEWAY_URL = window.OPENCLAW_URL || \"http://localhost:8080\";",
		"",
		"    async function pollStatus() {",
		"      try {",
		"        const res = await fetch(`${GATEWAY_URL}/health`);",
		"        const ok = res.ok;",
		"        document.getElementById(\"cluster-status\").textContent = ok ? \"Online\" : \"Degraded\";",
		"        document.getElementById(\"cluster-status\").className = `badge ${ok ? \"ok\" : \"warn\"}`;",
		"        document.querySelectorAll(\".status-dot\").forEach(d => d.className = `status-dot ${ok ? \"green\" : \"red\"}`);",
		"      } catch {",
		"        document.getElementById(\"cluster-status\").textContent = \"Offline\";",
		"        document.getElementById(\"cluster-status\").className = \"badge error\";",
		"      }",
		"    }",
		"",
		"    pollStatus();",
		"    setInterval(pollStatus, 5000);",
	}
	return strings.Join(lines, "\n") + "\n"
}

func buildDocument() *node {
	head := el("head", nil,
		el("meta", []attr{{"charset", "UTF-8"}}),
		el("meta", []attr{{"name", "viewport"}, {"content", "width=device-width, initial-scale=1.0"}}),
		textEl("title", nil, "OpenClaw — Gateway Dashboard"),
		el("link", []attr{{"rel", "stylesheet"}, {"href", "gateway-styles.css"}}),
	)

	header := el("header", nil,
		textEl("h1", nil, "OpenClaw Cluster"),
		textEl("span", []attr{{"id", "cluster-status"}, {"class", "badge"}}, "Checking..."),
	)

	gw1 := el("div", []attr{{"class", "card"}, {"id", "gw1"}},
		textEl("h2", nil, "Gateway 1"),
		textEl("p", []attr{{"class", "endpoint"}}, "gateway1.openclaw.internal"),
		el("div", []attr{{"class", "status-dot"}}),
	)
	gw2 := el("div", []attr{{"class", "card"}, {"id", "gw2"}},
		textEl("h2", nil, "Gateway 2"),
		textEl("p", []attr{{"class", "endpoint"}}, "gateway2.openclaw.internal"),
		el("div", []attr{{"class", "status-dot"}}),
	)

	grid := el("section", []attr{{"class", "grid"}}, gw1, gw2)

	theadRow := el("tr", nil,
		textEl("th", nil, "Node"),
		textEl("th", nil, "Latency"),
		textEl("th", nil, "Requests"),
		textEl("th", nil, "Status"),
	)
	thead := el("thead", nil, theadRow)
	tbody := el("tbody", []attr{{"id", "metrics-body"}},
		el("tr", nil, textEl("td", []attr{{"colspan", "4"}}, "Loading...")),
	)
	table := el("table", nil, thead, tbody)
	metrics := el("section", []attr{{"class", "metrics"}},
		textEl("h2", nil, "Node Metrics"),
		table,
	)

	main := el("main", nil, grid, metrics)

	script := rawEl("script", nil, scriptText())

	body := el("body", nil, header, main, script)

	return el("html", []attr{{"lang", "en"}}, head, body)
}

func main() {
	if len(os.Args) < 2 {
		fmt.Fprintf(os.Stderr, "usage: %s <output-file>\n", os.Args[0])
		os.Exit(1)
	}
	out := os.Args[1]

	var b strings.Builder
	b.WriteString("<!DOCTYPE html>\n")
	render(buildDocument(), 0, &b)

	if err := os.WriteFile(out, []byte(b.String()), 0644); err != nil {
		fmt.Fprintf(os.Stderr, "error writing %s: %v\n", out, err)
		os.Exit(1)
	}
}
