#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "f9f2312a7fd612abf2a0455f965e2e2093608a42587839e3d1d6f68ee55de15c", "source_sha256": "08fdd65a33a6ec90261b4ce48be82ca8338400da1b321dfc70a57bedabfa45aa", "target_language": "python"}
# App.css — portiert nach python
# Quelle: css, OpenClaw@main:src/App.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

"""Erzeugt das Stylesheet App.css und schreibt es in eine Datei."""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from pathlib import Path
from typing import Sequence


@dataclass(frozen=True)
class Declaration:
    """Eine einzelne CSS-Deklaration aus Eigenschaft und Wert."""

    name: str
    value: str | Sequence[str]

    def render(self, indent: str = "  ") -> str:
        if isinstance(self.value, str):
            return f"{indent}{self.name}: {self.value};"
        # Mehrzeiliger Wert: jede Ebene steht auf einer eigenen Zeile.
        lines = [f"{indent}{self.name}:"]
        last = len(self.value) - 1
        for index, layer in enumerate(self.value):
            suffix = ";" if index == last else ","
            lines.append(f"{indent}  {layer}{suffix}")
        return "\n".join(lines)


@dataclass(frozen=True)
class Rule:
    """Ein Regelblock mit einem oder mehreren Selektoren."""

    selectors: Sequence[str]
    declarations: Sequence[Declaration]

    def render(self) -> str:
        head = ",\n".join(self.selectors)
        body = "\n".join(declaration.render() for declaration in self.declarations)
        return f"{head} {{\n{body}\n}}"


@dataclass(frozen=True)
class Stylesheet:
    """Eine geordnete Sammlung von CSS-Regeln."""

    rules: Sequence[Rule]

    def render(self) -> str:
        return "\n\n".join(rule.render() for rule in self.rules) + "\n"


def build_stylesheet() -> Stylesheet:
    """Baut die Struktur des Stylesheets Regel für Regel auf."""
    return Stylesheet(
        rules=[
            Rule(
                selectors=[":root"],
                declarations=[
                    Declaration("color-scheme", "dark"),
                    Declaration(
                        "font-family",
                        "Inter, ui-sans-serif, system-ui, -apple-system, "
                        'BlinkMacSystemFont, "Segoe UI", sans-serif',
                    ),
                    Declaration("background", "#0b1020"),
                    Declaration("color", "#eef2ff"),
                ],
            ),
            Rule(
                selectors=["*"],
                declarations=[
                    Declaration("box-sizing", "border-box"),
                ],
            ),
            Rule(
                selectors=["body"],
                declarations=[
                    Declaration("margin", "0"),
                    Declaration("min-width", "320px"),
                    Declaration("min-height", "100vh"),
                    Declaration(
                        "background",
                        [
                            "radial-gradient(circle at 20% 20%, "
                            "rgba(56, 189, 248, 0.22), transparent 30rem)",
                            "radial-gradient(circle at 80% 10%, "
                            "rgba(168, 85, 247, 0.2), transparent 28rem)",
                            "linear-gradient(135deg, #050816 0%, "
                            "#111827 55%, #172033 100%)",
                        ],
                    ),
                ],
            ),
            Rule(
                selectors=[".page-shell"],
                declarations=[
                    Declaration("min-height", "100vh"),
                    Declaration("display", "grid"),
                    Declaration("place-items", "center"),
                    Declaration("padding", "2rem"),
                ],
            ),
            Rule(
                selectors=[".hero-card"],
                declarations=[
                    Declaration("width", "min(100%, 56rem)"),
                    Declaration("padding", "clamp(2rem, 6vw, 4.5rem)"),
                    Declaration("border", "1px solid rgba(148, 163, 184, 0.28)"),
                    Declaration("border-radius", "2rem"),
                    Declaration("background", "rgba(15, 23, 42, 0.72)"),
                    Declaration("box-shadow", "0 2rem 6rem rgba(0, 0, 0, 0.35)"),
                    Declaration("backdrop-filter", "blur(18px)"),
                ],
            ),
            Rule(
                selectors=[".eyebrow"],
                declarations=[
                    Declaration("margin", "0 0 1rem"),
                    Declaration("color", "#67e8f9"),
                    Declaration("font-size", "0.8rem"),
                    Declaration("font-weight", "700"),
                    Declaration("letter-spacing", "0.18em"),
                    Declaration("text-transform", "uppercase"),
                ],
            ),
            Rule(
                selectors=["h1"],
                declarations=[
                    Declaration("margin", "0"),
                    Declaration("max-width", "12ch"),
                    Declaration("font-size", "clamp(2.75rem, 8vw, 6rem)"),
                    Declaration("line-height", "0.95"),
                    Declaration("letter-spacing", "-0.06em"),
                ],
            ),
            Rule(
                selectors=[".lead"],
                declarations=[
                    Declaration("margin", "1.5rem 0 0"),
                    Declaration("max-width", "42rem"),
                    Declaration("color", "#cbd5e1"),
                    Declaration("font-size", "clamp(1.05rem, 2vw, 1.35rem)"),
                    Declaration("line-height", "1.65"),
                ],
            ),
            Rule(
                selectors=[".link-grid"],
                declarations=[
                    Declaration("display", "grid"),
                    Declaration("gap", "0.85rem"),
                    Declaration("margin-top", "2rem"),
                ],
            ),
            Rule(
                selectors=[".link-grid a"],
                declarations=[
                    Declaration("display", "flex"),
                    Declaration("align-items", "center"),
                    Declaration("justify-content", "space-between"),
                    Declaration("gap", "1rem"),
                    Declaration("padding", "1rem 1.15rem"),
                    Declaration("border", "1px solid rgba(148, 163, 184, 0.25)"),
                    Declaration("border-radius", "1rem"),
                    Declaration("color", "#f8fafc"),
                    Declaration("text-decoration", "none"),
                    Declaration("background", "rgba(255, 255, 255, 0.06)"),
                ],
            ),
            Rule(
                selectors=[".link-grid a:hover", ".link-grid a:focus-visible"],
                declarations=[
                    Declaration("border-color", "rgba(103, 232, 249, 0.75)"),
                    Declaration("outline", "none"),
                    Declaration("background", "rgba(103, 232, 249, 0.12)"),
                ],
            ),
        ]
    )


def parse_args(argv: Sequence[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Erzeugt das Stylesheet App.css und schreibt es in eine Datei.",
    )
    parser.add_argument(
        "output",
        nargs="?",
        default=Path("App.css"),
        type=Path,
        help="Zieldatei fuer das erzeugte Stylesheet (Standard: App.css)",
    )
    return parser.parse_args(argv)


def main(argv: Sequence[str] | None = None) -> int:
    args = parse_args(argv)
    css = build_stylesheet().render()
    args.output.write_text(css, encoding="utf-8", newline="\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
