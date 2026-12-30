// abstraction-provenance: {"artifact_sha256": "729bcfd3b0a237aef89a021d0e04cd0ca7a38720e205ce1a3be6cd46b9fc6fbc", "source_sha256": "b5362f96ce5158dfdc3dbdc64dc69474649ee2bc9fdc0026b9b87c0615d603ac", "target_language": "go"}
// usage.css — portiert nach go
// Quelle: css, Manager: usage.css
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"fmt"
	"os"
	"strings"
	"unicode"
)

type declaration struct {
	property string
	value    string
}

type node struct {
	header      string
	declarations []declaration
	children    []*node
	comment     string
	statement   bool
	container   bool
}

type parser struct {
	input string
	pos   int
}

func main() {
	if len(os.Args) != 2 {
		fmt.Fprintln(os.Stderr, "Aufruf: go run usage.go <Ausgabedatei>")
		os.Exit(2)
	}

	source, err := os.ReadFile("usage.css")
	if err != nil {
		fmt.Fprintf(os.Stderr, "usage.css lesen: %v\n", err)
		os.Exit(1)
	}

	p := &parser{input: string(source)}
	nodes, err := p.parseRules(false)
	if err != nil {
		fmt.Fprintf(os.Stderr, "usage.css parsen: %v\n", err)
		os.Exit(1)
	}

	var output strings.Builder
	for _, n := range nodes {
		writeNode(&output, n, 0)
	}

	if err := os.WriteFile(os.Args[1], []byte(output.String()), 0644); err != nil {
		fmt.Fprintf(os.Stderr, "Ausgabedatei schreiben: %v\n", err)
		os.Exit(1)
	}
}

func (p *parser) parseRules(nested bool) ([]*node, error) {
	var nodes []*node

	for {
		p.skipWhitespace()
		if p.pos >= len(p.input) {
			if nested {
				return nil, fmt.Errorf("unerwartetes Dateiende innerhalb eines Blocks")
			}
			return nodes, nil
		}

		if p.input[p.pos] == '}' {
			if !nested {
				return nil, fmt.Errorf("unerwartete schliessende Klammer an Position %d", p.pos)
			}
			p.pos++
			return nodes, nil
		}

		if strings.HasPrefix(p.input[p.pos:], "/*") {
			comment, err := p.readComment()
			if err != nil {
				return nil, err
			}
			nodes = append(nodes, &node{comment: comment})
			continue
		}

		header, delimiter, err := p.readUntilRuleDelimiter()
		if err != nil {
			return nil, err
		}
		header = strings.TrimSpace(header)

		if delimiter == '}' {
			if nested {
				p.pos++
				if header != "" {
					return nil, fmt.Errorf("unerwarteter Inhalt vor schliessender Klammer: %q", header)
				}
				return nodes, nil
			}
			return nil, fmt.Errorf("unerwartete schliessende Klammer an Position %d", p.pos)
		}

		if header == "" {
			if delimiter == ';' {
				p.pos++
				continue
			}
			return nil, fmt.Errorf("leere CSS-Regel an Position %d", p.pos)
		}

		switch delimiter {
		case ';':
			p.pos++
			nodes = append(nodes, &node{header: header, statement: true})
		case '{':
			p.pos++
			n := &node{header: header}
			if isRuleContainer(header) {
				n.container = true
				n.children, err = p.parseRules(true)
			} else {
				n.declarations, err = p.parseDeclarations()
			}
			if err != nil {
				return nil, err
			}
			nodes = append(nodes, n)
		default:
			return nil, fmt.Errorf("unvollstaendige CSS-Regel %q", header)
		}
	}
}

func (p *parser) parseDeclarations() ([]declaration, error) {
	var declarations []declaration

	for {
		p.skipWhitespace()
		if p.pos >= len(p.input) {
			return nil, fmt.Errorf("unerwartetes Dateiende innerhalb einer Deklaration")
		}

		if p.input[p.pos] == '}' {
			p.pos++
			return declarations, nil
		}

		if strings.HasPrefix(p.input[p.pos:], "/*") {
			if _, err := p.readComment(); err != nil {
				return nil, err
			}
			continue
		}

		segment, delimiter, err := p.readDeclarationSegment()
		if err != nil {
			return nil, err
		}
		segment = strings.TrimSpace(segment)

		if segment != "" {
			colon := strings.IndexByte(segment, ':')
			if colon < 0 {
				return nil, fmt.Errorf("ungueltige Deklaration %q", segment)
			}
			property := strings.TrimSpace(segment[:colon])
			value := strings.TrimSpace(segment[colon+1:])
			if property == "" || value == "" {
				return nil, fmt.Errorf("unvollstaendige Deklaration %q", segment)
			}
			declarations = append(declarations, declaration{
				property: property,
				value:    value,
			})
		}

		switch delimiter {
		case ';':
			p.pos++
		case '}':
			p.pos++
			return declarations, nil
		default:
			return nil, fmt.Errorf("unvollstaendiger Deklarationsblock")
		}
	}
}

func (p *parser) readUntilRuleDelimiter() (string, byte, error) {
	start := p.pos
	quote := byte(0)
	parenDepth := 0
	bracketDepth := 0

	for p.pos < len(p.input) {
		c := p.input[p.pos]

		if quote != 0 {
			if c == '\\' {
				p.pos += 2
				continue
			}
			if c == quote {
				quote = 0
			}
			p.pos++
			continue
		}

		if strings.HasPrefix(p.input[p.pos:], "/*") {
			if _, err := p.readComment(); err != nil {
				return "", 0, err
			}
			continue
		}

		switch c {
		case '\'', '"':
			quote = c
		case '(':
			parenDepth++
		case ')':
			if parenDepth > 0 {
				parenDepth--
			}
		case '[':
			bracketDepth++
		case ']':
			if bracketDepth > 0 {
				bracketDepth--
			}
		case '{', ';', '}':
			if parenDepth == 0 && bracketDepth == 0 {
				return p.input[start:p.pos], c, nil
			}
		}
		p.pos++
	}

	if quote != 0 {
		return "", 0, fmt.Errorf("nicht geschlossenes Anfuehrungszeichen")
	}
	return p.input[start:p.pos], 0, nil
}

func (p *parser) readDeclarationSegment() (string, byte, error) {
	start := p.pos
	quote := byte(0)
	parenDepth := 0
	bracketDepth := 0

	for p.pos < len(p.input) {
		c := p.input[p.pos]

		if quote != 0 {
			if c == '\\' {
				p.pos += 2
				continue
			}
			if c == quote {
				quote = 0
			}
			p.pos++
			continue
		}

		if strings.HasPrefix(p.input[p.pos:], "/*") {
			if _, err := p.readComment(); err != nil {
				return "", 0, err
			}
			continue
		}

		switch c {
		case '\'', '"':
			quote = c
		case '(':
			parenDepth++
		case ')':
			if parenDepth > 0 {
				parenDepth--
			}
		case '[':
			bracketDepth++
		case ']':
			if bracketDepth > 0 {
				bracketDepth--
			}
		case ';', '}':
			if parenDepth == 0 && bracketDepth == 0 {
				return p.input[start:p.pos], c, nil
			}
		case '{':
			if parenDepth == 0 && bracketDepth == 0 {
				return "", 0, fmt.Errorf("unerwartete geschweifte Klammer in Deklaration")
			}
		}
		p.pos++
	}

	if quote != 0 {
		return "", 0, fmt.Errorf("nicht geschlossenes Anfuehrungszeichen")
	}
	return "", 0, fmt.Errorf("unerwartetes Dateiende in Deklaration")
}

func (p *parser) readComment() (string, error) {
	start := p.pos
	end := strings.Index(p.input[p.pos+2:], "*/")
	if end < 0 {
		return "", fmt.Errorf("nicht geschlossener CSS-Kommentar")
	}
	p.pos += end + 4
	return p.input[start:p.pos], nil
}

func (p *parser) skipWhitespace() {
	for p.pos < len(p.input) {
		if strings.HasPrefix(p.input[p.pos:], "/*") {
			if _, err := p.readComment(); err != nil {
				return
			}
			continue
		}
		r := rune(p.input[p.pos])
		if !unicode.IsSpace(r) {
			return
		}
		p.pos++
	}
}

func isRuleContainer(header string) bool {
	h := strings.ToLower(strings.TrimSpace(header))
	return strings.HasPrefix(h, "@container") ||
		strings.HasPrefix(h, "@media") ||
		strings.HasPrefix(h, "@keyframes") ||
		strings.HasPrefix(h, "@-webkit-keyframes")
}

func writeNode(out *strings.Builder, n *node, depth int) {
	indent := strings.Repeat("  ", depth)

	if n.comment != "" {
		out.WriteString(indent)
		out.WriteString(n.comment)
		out.WriteByte('\n')
		return
	}

	out.WriteString(indent)
	out.WriteString(n.header)

	if n.statement {
		out.WriteString(";\n")
		return
	}

	out.WriteString(" {\n")
	if n.container {
		for _, child := range n.children {
			writeNode(out, child, depth+1)
		}
	} else {
		for _, d := range n.declarations {
			out.WriteString(strings.Repeat("  ", depth+1))
			out.WriteString(d.property)
			out.WriteString(": ")
			out.WriteString(d.value)
			out.WriteString(";\n")
		}
	}
	out.WriteString(indent)
	out.WriteString("}\n")
}
