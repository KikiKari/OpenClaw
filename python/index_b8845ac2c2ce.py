#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "f09f52f75530520b2bfc42ba7cae83ea5707c7ab95fa517337595f70a5f126e5", "source_sha256": "daf22c296c801d3d533083361cc59fbdc22e5bfe528aa4bad1973b54cc5448a4", "target_language": "python"}
# index.css — portiert nach python
# Quelle: css, OpenClaw@main:src/index.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

"""Erzeugt die CSS-Datei index.css aus einer nachvollziehbaren Struktur."""

import sys


def render_declaration(prop, value_lines):
    """Rendert eine CSS-Deklaration inklusive mehrzeiliger Werte."""
    first = f"  {prop}: {value_lines[0]}"
    rest = [f"    {line}" for line in value_lines[1:]]
    return "\n".join([first] + rest) + ";"


def render_rule(selector, declarations):
    """Rendert eine CSS-Regel mit Selektor und Deklarationen."""
    body = "\n".join(render_declaration(prop, value) for prop, value in declarations)
    return f"{selector} {{\n{body}\n}}"


def build_css():
    """Baut das CSS-Dokument aus Regeln und Deklarationen auf."""
    rules = [
        (
            "body",
            [
                ("margin", ["0"]),
                (
                    "font-family",
                    [
                        "-apple-system, BlinkMacSystemFont, 'Segoe UI', 'Roboto', 'Oxygen',",
                        "'Ubuntu', 'Cantarell', 'Fira Sans', 'Droid Sans', 'Helvetica Neue',",
                        "sans-serif",
                    ],
                ),
                ("-webkit-font-smoothing", ["antialiased"]),
                ("-moz-osx-font-smoothing", ["grayscale"]),
            ],
        ),
        (
            "code",
            [
                (
                    "font-family",
                    [
                        "source-code-pro, Menlo, Monaco, Consolas, 'Courier New',",
                        "monospace",
                    ],
                ),
            ],
        ),
    ]
    return "\n\n".join(render_rule(selector, declarations) for selector, declarations in rules) + "\n"


def main():
    if len(sys.argv) != 2:
        print(f"Usage: {sys.argv[0]} <output-file>", file=sys.stderr)
        sys.exit(1)

    css = build_css()
    with open(sys.argv[1], "w", encoding="utf-8") as f:
        f.write(css)


if __name__ == "__main__":
    main()
