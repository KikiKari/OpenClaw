// abstraction-provenance: {"artifact_sha256": "0c49975c17f430b1996205d356ab91f54c830c77f497a5c4ade3ec9fe42e54af", "source_sha256": "daf22c296c801d3d533083361cc59fbdc22e5bfe528aa4bad1973b54cc5448a4", "target_language": "go"}
// index.css — portiert nach go
// Quelle: css, OpenClaw@main:src/index.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

//usr/bin/env go run "$0" "$@"; exit $?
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

type Rule struct {
	Selector     string
	Declarations []Declaration
}

type Stylesheet struct {
	Rules []Rule
}

func multilineValue(lines ...string) string {
	return strings.Join(lines, "\n    ")
}

func buildStylesheet() Stylesheet {
	return Stylesheet{
		Rules: []Rule{
			{
				Selector: "body",
				Declarations: []Declaration{
					{Property: "margin", Value: "0"},
					{Property: "font-family", Value: multilineValue(
						"-apple-system, BlinkMacSystemFont, 'Segoe UI', 'Roboto', 'Oxygen',",
						"'Ubuntu', 'Cantarell', 'Fira Sans', 'Droid Sans', 'Helvetica Neue',",
						"sans-serif",
					)},
					{Property: "-webkit-font-smoothing", Value: "antialiased"},
					{Property: "-moz-osx-font-smoothing", Value: "grayscale"},
				},
			},
			{
				Selector: "code",
				Declarations: []Declaration{
					{Property: "font-family", Value: multilineValue(
						"source-code-pro, Menlo, Monaco, Consolas, 'Courier New',",
						"monospace",
					)},
				},
			},
		},
	}
}

func render(s Stylesheet) string {
	var b strings.Builder
	for i, rule := range s.Rules {
		if i > 0 {
			b.WriteString("\n")
		}
		b.WriteString(rule.Selector)
		b.WriteString(" {\n")
		for _, decl := range rule.Declarations {
			b.WriteString("  ")
			b.WriteString(decl.Property)
			b.WriteString(": ")
			b.WriteString(decl.Value)
			b.WriteString(";\n")
		}
		b.WriteString("}\n")
	}
	return b.String()
}

func main() {
	if len(os.Args) != 2 {
		fmt.Fprintf(os.Stderr, "Usage: %s <output-file>\n", os.Args[0])
		os.Exit(1)
	}

	outputPath := os.Args[1]
	css := render(buildStylesheet())

	if err := os.WriteFile(outputPath, []byte(css), 0644); err != nil {
		fmt.Fprintf(os.Stderr, "Error writing %s: %v\n", outputPath, err)
		os.Exit(1)
	}
}
