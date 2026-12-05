#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "7bd83bfa18c750551136e5a590c53856fd92c2aeea47887fcb86e0efe9eb2df5", "source_sha256": "47d390b58fc734629c213c66e58cb7f0c68bbd896bac294215d12289e5e21c07", "target_language": "python"}
# gateway-styles.css — portiert nach python
# Quelle: css, OpenClaw@main:examples/gateway-styles.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

"""Erzeugt das Stylesheet gateway-styles.css fuer das OpenClaw Gateway Dashboard."""

from __future__ import annotations

import argparse
import sys
from dataclasses import dataclass, field
from pathlib import Path


@dataclass
class Declaration:
    """Eine einzelne CSS-Deklaration (Eigenschaft + Wert)."""

    prop: str
    value: str
    # Trenner nach dem Semikolon; nur in kompakten Regeln relevant
    sep: str = " "


@dataclass
class Rule:
    """Ein CSS-Regelsatz mit Selektor und Deklarationen."""

    selector: str
    declarations: list[Declaration] = field(default_factory=list)
    compact: bool = False   # Regel in einer Zeile ausgeben
    pad: int = 0            # zusaetzliche Leerzeichen vor der oeffnenden Klammer
    align: bool = False     # Werte spaltenweise ausrichten

    def render(self) -> str:
        if self.compact:
            parts: list[str] = []
            last = len(self.declarations) - 1
            for index, decl in enumerate(self.declarations):
                sep = decl.sep if index < last else " "
                parts.append(f"{decl.prop}: {decl.value};{sep}")
            return f"{self.selector}{' ' * self.pad} {{ {''.join(parts)}}}"

        if self.align:
            width = max(len(d.prop) for d in self.declarations) + 1 + 2
            body = [f"  {d.prop + ':':<{width}}{d.value};" for d in self.declarations]
        else:
            body = [f"  {d.prop}: {d.value};" for d in self.declarations]

        return "\n".join([f"{self.selector}{' ' * self.pad} {{", *body, "}"])


@dataclass
class Comment:
    """Ein CSS-Kommentar."""

    text: str

    def render(self) -> str:
        return f"/* {self.text} */"


def build_stylesheet() -> str:
    """Baut das vollstaendige Stylesheet als Text auf."""
    nodes: list[tuple[str, bool]] = []

    def add(node: Comment | Rule, blank_after: bool = True) -> None:
        nodes.append((node.render(), blank_after))

    add(Comment("OpenClaw Gateway Dashboard"))

    add(
        Rule(
            "*, *::before, *::after",
            [
                Declaration("box-sizing", "border-box"),
                Declaration("margin", "0"),
                Declaration("padding", "0"),
            ],
            compact=True,
        )
    )

    add(
        Rule(
            ":root",
            [
                Declaration("--bg", "#0d1117"),
                Declaration("--surface", "#161b22"),
                Declaration("--border", "#30363d"),
                Declaration("--text", "#e6edf3"),
                Declaration("--muted", "#8b949e"),
                Declaration("--green", "#3fb950"),
                Declaration("--yellow", "#d29922"),
                Declaration("--red", "#f85149"),
                Declaration("--accent", "#58a6ff"),
            ],
            align=True,
        )
    )

    add(
        Rule(
            "body",
            [
                Declaration("background", "var(--bg)"),
                Declaration("color", "var(--text)"),
                Declaration(
                    "font-family",
                    '-apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif',
                ),
                Declaration("min-height", "100vh"),
            ],
        )
    )

    add(
        Rule(
            "header",
            [
                Declaration("display", "flex"),
                Declaration("align-items", "center"),
                Declaration("gap", "1rem"),
                Declaration("padding", "1.25rem 2rem"),
                Declaration("border-bottom", "1px solid var(--border)"),
                Declaration("background", "var(--surface)"),
            ],
        )
    )

    add(
        Rule(
            "header h1",
            [
                Declaration("font-size", "1.25rem"),
                Declaration("color", "var(--accent)"),
            ],
            compact=True,
        )
    )

    add(
        Rule(
            ".badge",
            [
                Declaration("padding", ".25rem .75rem"),
                Declaration("border-radius", "999px"),
                Declaration("font-size", ".75rem"),
                Declaration("font-weight", "600"),
                Declaration("background", "var(--border)"),
                Declaration("color", "var(--muted)"),
            ],
        ),
        blank_after=False,
    )

    add(
        Rule(
            ".badge.ok",
            [
                Declaration("background", "#1a3a2a"),
                Declaration("color", "var(--green)"),
            ],
            compact=True,
            pad=4,
        ),
        blank_after=False,
    )

    add(
        Rule(
            ".badge.warn",
            [
                Declaration("background", "#3a2e0a"),
                Declaration("color", "var(--yellow)"),
            ],
            compact=True,
            pad=2,
        ),
        blank_after=False,
    )

    add(
        Rule(
            ".badge.error",
            [
                Declaration("background", "#3a1010"),
                Declaration("color", "var(--red)"),
            ],
            compact=True,
            pad=1,
        )
    )

    add(
        Rule(
            "main",
            [
                Declaration("padding", "2rem"),
                Declaration("max-width", "960px"),
                Declaration("margin", "0 auto"),
            ],
            compact=True,
        )
    )

    add(
        Rule(
            ".grid",
            [
                Declaration("display", "grid"),
                Declaration(
                    "grid-template-columns", "repeat(auto-fit, minmax(260px, 1fr))"
                ),
                Declaration("gap", "1rem"),
                Declaration("margin-bottom", "2rem"),
            ],
        )
    )

    add(
        Rule(
            ".card",
            [
                Declaration("background", "var(--surface)"),
                Declaration("border", "1px solid var(--border)"),
                Declaration("border-radius", "8px"),
                Declaration("padding", "1.25rem"),
                Declaration("position", "relative"),
            ],
        )
    )

    add(
        Rule(
            ".card h2",
            [
                Declaration("font-size", "1rem"),
                Declaration("margin-bottom", ".25rem"),
            ],
            compact=True,
            pad=3,
        ),
        blank_after=False,
    )

    add(
        Rule(
            ".card .endpoint",
            [
                Declaration("font-size", ".8rem"),
                Declaration("color", "var(--muted)"),
            ],
            compact=True,
            pad=1,
        )
    )

    add(
        Rule(
            ".status-dot",
            [
                Declaration("position", "absolute"),
                Declaration("top", "1.25rem"),
                Declaration("right", "1.25rem"),
                Declaration("width", "10px"),
                Declaration("height", "10px"),
                Declaration("border-radius", "50%"),
                Declaration("background", "var(--border)"),
            ],
        ),
        blank_after=False,
    )

    add(
        Rule(
            ".status-dot.green",
            [
                Declaration("background", "var(--green)"),
                Declaration("box-shadow", "0 0 6px var(--green)"),
            ],
            compact=True,
            pad=1,
        ),
        blank_after=False,
    )

    add(
        Rule(
            ".status-dot.red",
            [
                Declaration("background", "var(--red)", sep="   "),
                Declaration("box-shadow", "0 0 6px var(--red)"),
            ],
            compact=True,
            pad=3,
        )
    )

    add(
        Rule(
            ".metrics h2",
            [
                Declaration("font-size", "1rem"),
                Declaration("margin-bottom", "1rem"),
            ],
            compact=True,
        )
    )

    add(
        Rule(
            "table",
            [
                Declaration("width", "100%"),
                Declaration("border-collapse", "collapse"),
                Declaration("font-size", ".875rem"),
            ],
        ),
        blank_after=False,
    )

    add(
        Rule(
            "th, td",
            [
                Declaration("padding", ".625rem 1rem"),
                Declaration("text-align", "left"),
                Declaration("border-bottom", "1px solid var(--border)"),
            ],
        ),
        blank_after=False,
    )

    add(
        Rule(
            "th",
            [
                Declaration("color", "var(--muted)"),
                Declaration("font-weight", "500"),
            ],
            compact=True,
        ),
        blank_after=False,
    )

    add(
        Rule(
            "tr:last-child td",
            [Declaration("border-bottom", "none")],
            compact=True,
        )
    )

    chunks: list[str] = []
    for text, blank_after in nodes:
        chunks.append(text)
        chunks.append("\n\n" if blank_after else "\n")

    return "".join(chunks).rstrip("\n") + "\n"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Erzeugt das Stylesheet gateway-styles.css."
    )
    parser.add_argument(
        "output",
        nargs="?",
        default="gateway-styles.css",
        help="Zieldatei; '-' schreibt nach stdout (Standard: gateway-styles.css)",
    )
    args = parser.parse_args(argv)

    css = build_stylesheet()

    if args.output == "-":
        sys.stdout.write(css)
        sys.stdout.flush()
    else:
        Path(args.output).write_text(css, encoding="utf-8")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
