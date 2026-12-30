// abstraction-provenance: {"artifact_sha256": "6dd095d6fbb8c0fbd46b15ba63f3f946c45fa06fed3b594a950a216cdea8f268", "source_sha256": "db924e0690ebb1828086a3647ae073c3959f9a0ddf48814dea75068fb2038ce8", "target_language": "go"}
// components.css — portiert nach go
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/components.css
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"fmt"
	"os"
	"strings"
)

type node struct {
	text     string
	children []node
	block    bool
}

type parser struct {
	src string
	pos int
}

func (p *parser) parseContainer(nested bool) ([]node, error) {
	var nodes []node
	start := p.pos

	for p.pos < len(p.src) {
		if strings.HasPrefix(p.src[p.pos:], "/*") {
			end := strings.Index(p.src[p.pos+2:], "*/")
			if end < 0 {
				return nil, fmt.Errorf("nicht abgeschlossener CSS-Kommentar")
			}
			p.pos += end + 4
			continue
		}

		switch p.src[p.pos] {
		case '\'', '"':
			quote := p.src[p.pos]
			p.pos++
			for p.pos < len(p.src) {
				if p.src[p.pos] == '\\' {
					p.pos += 2
					continue
				}
				if p.src[p.pos] == quote {
					p.pos++
					break
				}
				p.pos++
			}
			if p.pos > len(p.src) {
				return nil, fmt.Errorf("nicht abgeschlossener CSS-String")
			}
		case '{':
			nodes = append(nodes, node{text: p.src[start:p.pos]})
			p.pos++
			children, err := p.parseContainer(true)
			if err != nil {
				return nil, err
			}
			nodes = append(nodes, node{children: children, block: true})
			start = p.pos
		case '}':
			if !nested {
				return nil, fmt.Errorf("unerwartete schliessende Klammer")
			}
			nodes = append(nodes, node{text: p.src[start:p.pos]})
			p.pos++
			return nodes, nil
		default:
			p.pos++
		}
	}

	if nested {
		return nil, fmt.Errorf("nicht abgeschlossene CSS-Regel")
	}
	nodes = append(nodes, node{text: p.src[start:p.pos]})
	return nodes, nil
}

func writeNodes(b *strings.Builder, nodes []node) {
	for _, n := range nodes {
		if !n.block {
			b.WriteString(n.text)
			continue
		}
		b.WriteByte('{')
		writeNodes(b, n.children)
		b.WriteByte('}')
	}
}

func main() {
	if len(os.Args) != 2 {
		fmt.Fprintln(os.Stderr, "Verwendung: go run components.go AUSGABEDATEI")
		os.Exit(2)
	}

	source, err := os.ReadFile("components.css")
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}

	p := parser{src: string(source)}
	tree, err := p.parseContainer(false)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}

	var output strings.Builder
	writeNodes(&output, tree)

	if err := os.WriteFile(os.Args[1], []byte(output.String()), 0644); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
