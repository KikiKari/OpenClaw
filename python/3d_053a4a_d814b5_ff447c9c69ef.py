#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "a5909870b9c0cfd9dc772a8f273ec653e5bdc4a990a6177d073a8cc3e3912e7a", "source_sha256": "d814b5fa581b3080572e19531ba742ecaaed31a441357b0bd0b5136aaeffef55", "target_language": "python"}
# 3d_053a4a.css — portiert nach python
# Quelle: css, Projects@abstractions:css/3d_053a4a.css
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
"""
Generiert die CSS-Datei 3d_053a4a.css strukturiert aus Python-Datenstrukturen.
"""

from __future__ import annotations
import argparse
import sys
from dataclasses import dataclass, field
from typing import Iterable


@dataclass(frozen=True, slots=True)
class Property:
    name: str
    value: str

    def __str__(self) -> str:
        return f"{self.name}:{self.value}"


@dataclass(frozen=True, slots=True)
class Rule:
    selector: str
    properties: tuple[Property, ...] = field(default_factory=tuple)

    def __str__(self) -> str:
        if not self.properties:
            return f"{self.selector}{{}}"
        props = ";".join(str(p) for p in self.properties)
        return f"{self.selector}{{{props}}}"


@dataclass(frozen=True, slots=True)
class MediaQuery:
    condition: str
    rules: tuple[Rule, ...] = field(default_factory=tuple)

    def __str__(self) -> str:
        inner = "\n".join(f"  {r}" for r in self.rules)
        return f"@media {self.condition}{{\n{inner}\n}}"


@dataclass(frozen=True, slots=True)
class Stylesheet:
    rules: tuple[Rule, ...] = field(default_factory=tuple)
    media_queries: tuple[MediaQuery, ...] = field(default_factory=tuple)

    def __str__(self) -> str:
        parts: list[str] = []
        parts.extend(str(r) for r in self.rules)
        parts.extend(str(m) for m in self.media_queries)
        return "\n".join(parts)


def p(name: str, value: str) -> Property:
    return Property(name, value)


def rule(selector: str, *props: Property) -> Rule:
    return Rule(selector, props)


def media(condition: str, *rules: Rule) -> MediaQuery:
    return MediaQuery(condition, rules)


def build_stylesheet() -> Stylesheet:
    # :root block
    root_props = (
        p("--bg", "#fbfaf7"),
        p("--panel", "#fff"),
        p("--line", "#e6e3dc"),
        p("--text", "#16191d"),
        p("--muted", "#5f6773"),
        p("--ac", "#b45309"),
        p("--buehne", "#0e1420"),
        p("--buehne-line", "#1d2739"),
        p("color-scheme", "light"),
    )

    # Dark mode media query
    dark_root_props = (
        p("--bg", "#0f1115"),
        p("--panel", "#171a21"),
        p("--line", "#262b36"),
        p("--text", "#f2f4f8"),
        p("--muted", "#9aa3b2"),
        p("color-scheme", "dark"),
    )

    # Base rules
    base_rules = (
        rule("*", p("box-sizing", "border-box")),
        rule(
            "body",
            p("margin", "0"),
            p("background", "var(--bg)"),
            p("color", "var(--text)"),
            p(
                "font",
                '15px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif',
            ),
        ),
        rule(
            ".wrap",
            p("max-width", "1240px"),
            p("margin", "0 auto"),
            p("padding", "34px 22px 60px"),
        ),
        rule(
            ".technik",
            p("font-size", "12px"),
            p("font-weight", "700"),
            p("letter-spacing", ".1em"),
            p("text-transform", "uppercase"),
            p("color", "var(--ac)"),
            p("margin", "0 0 10px"),
        ),
        rule(
            "h1",
            p("font-size", "clamp(30px,5vw,52px)"),
            p("line-height", "1.05"),
            p("margin", "0 0 14px"),
            p("letter-spacing", "-.03em"),
        ),
        rule(
            ".lede",
            p("font-size", "16.5px"),
            p("color", "var(--muted)"),
            p("max-width", "62ch"),
            p("margin", "0 0 26px"),
        ),
        rule(
            ".raster",
            p("display", "grid"),
            p("grid-template-columns", "minmax(0,1fr) 288px"),
            p("gap", "18px"),
            p("align-items", "start"),
        ),
        rule(
            ".buehne",
            p("position", "relative"),
            p("background", "var(--buehne)"),
            p("border-radius", "14px"),
            p("overflow", "hidden"),
            p("min-height", "520px"),
            p("aspect-ratio", "16/11"),
        ),
        rule(".buehne canvas", p("display", "block"), p("width", "100%"), p("height", "100%")),
        rule(
            ".knoepfe",
            p("position", "absolute"),
            p("top", "14px"),
            p("right", "14px"),
            p("display", "flex"),
            p("gap", "8px"),
            p("z-index", "2"),
        ),
        rule(
            "button",
            p("font", "inherit"),
            p("font-size", "14px"),
            p("font-weight", "650"),
            p("padding", "9px 14px"),
            p("border-radius", "9px"),
            p("border", "1px solid var(--line)"),
            p("background", "var(--panel)"),
            p("color", "var(--text)"),
            p("cursor", "pointer"),
        ),
        rule("button:hover", p("border-color", "var(--ac)")),
        rule(
            'button[aria-pressed="true"]',
            p("background", "var(--ac)"),
            p("border-color", "var(--ac)"),
            p("color", "#fff"),
        ),
        rule(
            ".karte",
            p("background", "var(--panel)"),
            p("border", "1px solid var(--line)"),
            p("border-radius", "14px"),
            p("padding", "20px"),
        ),
        rule(
            ".karte h2",
            p("font-size", "11px"),
            p("font-weight", "700"),
            p("letter-spacing", ".09em"),
            p("text-transform", "uppercase"),
            p("color", "var(--muted)"),
            p("margin", "0 0 12px"),
        ),
        rule(
            ".karte h3",
            p("font-size", "23px"),
            p("margin", "0 0 4px"),
            p("letter-spacing", "-.02em"),
        ),
        rule(
            ".karte .sub",
            p("color", "var(--muted)"),
            p("margin", "0 0 18px"),
            p("font-size", "14.5px"),
        ),
        rule(
            ".feld",
            p("border-top", "1px solid var(--line)"),
            p("padding", "12px 0 0"),
            p("margin", "0 0 12px"),
        ),
        rule(
            ".feld dt",
            p("font-size", "11px"),
            p("font-weight", "700"),
            p("letter-spacing", ".08em"),
            p("text-transform", "uppercase"),
            p("color", "var(--muted)"),
            p("margin", "0 0 3px"),
        ),
        rule(".feld dd", p("margin", "0"), p("font-weight", "650")),
        rule(".blaettern", p("display", "flex"), p("gap", "8px"), p("margin-top", "16px")),
        rule(
            ".blaettern button",
            p("flex", "1"),
            p("text-align", "center"),
            p("line-height", "1.25"),
            p("padding", "11px 8px"),
        ),
        rule(
            ".legende",
            p("display", "flex"),
            p("gap", "22px"),
            p("flex-wrap", "wrap"),
            p("margin", "16px 0 0"),
            p("font-size", "13.5px"),
            p("color", "var(--muted)"),
        ),
        rule(
            ".legende span",
            p("display", "inline-flex"),
            p("align-items", "center"),
            p("gap", "9px"),
        ),
        rule(
            ".strich",
            p("width", "30px"),
            p("height", "0"),
            p("border-top-width", "3px"),
            p("border-top-style", "solid"),
            p("display", "inline-block"),
        ),
        rule(
            ".fuss",
            p("margin", "14px 0 0"),
            p("font-size", "13px"),
            p("color", "var(--muted)"),
            p("max-width", "80ch"),
        ),
        rule(".fehler", p("padding", "40px"), p("text-align", "center"), p("color", "var(--muted)")),
        rule("a", p("color", "var(--ac)")),
    )

    # Responsive media query
    responsive_rules = (
        rule(".raster", p("grid-template-columns", "1fr")),
    )

    return Stylesheet(
        rules=(rule(":root", *root_props), *base_rules),
        media_queries=(
            media("(prefers-color-scheme: dark)", rule(":root", *dark_root_props)),
            media("(max-width:880px)", *responsive_rules),
        ),
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Erzeugt die CSS-Datei 3d_053a4a.css aus strukturierter Definition."
    )
    parser.add_argument(
        "-o",
        "--output",
        required=True,
        help="Zieldatei, in die das CSS geschrieben wird",
    )
    args = parser.parse_args(argv)

    stylesheet = build_stylesheet()
    css_text = str(stylesheet)

    try:
        with open(args.output, "w", encoding="utf-8") as f:
            f.write(css_text)
    except OSError as e:
        print(f"Fehler beim Schreiben von {args.output}: {e}", file=sys.stderr)
        return 1

    return 0


if __name__ == "__main__":
    sys.exit(main())
