#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "aa319b5dd4d33cd2e3fc4ff7bc172cf95b6232cbbc64c859f2575cea653bf2ef", "source_sha256": "95227f9e2ba2e2e41094409499e5b03a4109244c9be8a8c229adb9da8e8d8b95", "target_language": "python"}
# 3d_5bc054.css — portiert nach python
# Quelle: css, Projects@abstractions:css/3d_5bc054.css
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
"""
Generiert die CSS-Datei 3d_5bc054.css strukturiert.
"""

from __future__ import annotations
import argparse
import sys
from dataclasses import dataclass, field
from typing import List, Optional


@dataclass
class Declaration:
    property: str
    value: str


@dataclass
class Rule:
    selector: str
    declarations: List[Declaration] = field(default_factory=list)
    comment: Optional[str] = None


@dataclass
class MediaQuery:
    condition: str
    rules: List[Rule] = field(default_factory=list)
    comment: Optional[str] = None


@dataclass
class Stylesheet:
    rules: List[Rule] = field(default_factory=list)
    media_queries: List[MediaQuery] = field(default_factory=list)
    header_comments: List[str] = field(default_factory=list)

    def add_rule(self, selector: str, declarations: List[Declaration], comment: Optional[str] = None) -> None:
        self.rules.append(Rule(selector, declarations, comment))

    def add_media(self, condition: str, rules: List[Rule], comment: Optional[str] = None) -> None:
        self.media_queries.append(MediaQuery(condition, rules, comment))

    def render(self) -> str:
        lines: List[str] = []

        for c in self.header_comments:
            lines.append(f"/* {c} */")
        if self.header_comments:
            lines.append("")

        for rule in self.rules:
            if rule.comment:
                lines.append(f"/* {rule.comment} */")
            lines.append(f"{rule.selector} {{")
            for decl in rule.declarations:
                lines.append(f"  {decl.property}: {decl.value};")
            lines.append("}")
            lines.append("")

        for mq in self.media_queries:
            if mq.comment:
                lines.append(f"/* {mq.comment} */")
            lines.append(f"@media {mq.condition} {{")
            for rule in mq.rules:
                if rule.comment:
                    lines.append(f"  /* {rule.comment} */")
                lines.append(f"  {rule.selector} {{")
                for decl in rule.declarations:
                    lines.append(f"    {decl.property}: {decl.value};")
                lines.append("  }")
                lines.append("")
            lines.append("}")
            lines.append("")

        return "\n".join(line.rstrip() for line in lines).rstrip() + "\n"


def build_stylesheet() -> Stylesheet:
    ss = Stylesheet()

    ss.header_comments = [
        'abstraction-provenance: {"artifact_sha256": "806a7f648acc5639f9e94bb0b8f19f97f1b94965abcc01a4c7381ea591616f48", "source_sha256": "5bc0543222393c29f2fc00ec7f76c45b3a68ffa6cf0bb3850c18dd51a0a99b13", "target_language": "css"}',
        "3d.html — portiert nach css",
        "Quelle: html, Projects@tagesstatus-live-public:public/3d.html",
        "Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py",
    ]

    # :root
    ss.add_rule(":root", [
        Declaration("--bg", "#fbfaf7"),
        Declaration("--panel", "#fff"),
        Declaration("--line", "#e6e3dc"),
        Declaration("--text", "#16191d"),
        Declaration("--muted", "#5f6773"),
        Declaration("--ac", "#0f766e"),
        Declaration("--buehne", "#0e1420"),
        Declaration("--buehne-line", "#1d2739"),
        Declaration("color-scheme", "light"),
    ])

    # Dark mode media query
    dark_rules = [
        Rule(":root", [
            Declaration("--bg", "#0f1115"),
            Declaration("--panel", "#171a21"),
            Declaration("--line", "#262b36"),
            Declaration("--text", "#f2f4f8"),
            Declaration("--muted", "#9aa3b2"),
            Declaration("color-scheme", "dark"),
        ]),
    ]
    ss.add_media("(prefers-color-scheme: dark)", dark_rules)

    # Universal selector
    ss.add_rule("*", [
        Declaration("box-sizing", "border-box"),
    ])

    # body
    ss.add_rule("body", [
        Declaration("margin", "0"),
        Declaration("background", "var(--bg)"),
        Declaration("color", "var(--text)"),
        Declaration("font", '15px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif'),
    ])

    # .wrap
    ss.add_rule(".wrap", [
        Declaration("max-width", "1240px"),
        Declaration("margin", "0 auto"),
        Declaration("padding", "34px 22px 60px"),
    ])

    # .technik
    ss.add_rule(".technik", [
        Declaration("font-size", "12px"),
        Declaration("font-weight", "700"),
        Declaration("letter-spacing", ".1em"),
        Declaration("text-transform", "uppercase"),
        Declaration("color", "var(--ac)"),
        Declaration("margin", "0 0 10px"),
    ])

    # h1
    ss.add_rule("h1", [
        Declaration("font-size", "clamp(30px,5vw,52px)"),
        Declaration("line-height", "1.05"),
        Declaration("margin", "0 0 14px"),
        Declaration("letter-spacing", "-.03em"),
    ])

    # .lede
    ss.add_rule(".lede", [
        Declaration("font-size", "16.5px"),
        Declaration("color", "var(--muted)"),
        Declaration("max-width", "62ch"),
        Declaration("margin", "0 0 26px"),
    ])

    # .raster
    ss.add_rule(".raster", [
        Declaration("display", "grid"),
        Declaration("grid-template-columns", "minmax(0,1fr) 288px"),
        Declaration("gap", "18px"),
        Declaration("align-items", "start"),
    ])

    # .raster responsive
    ss.add_media("(max-width:880px)", [
        Rule(".raster", [
            Declaration("grid-template-columns", "1fr"),
        ]),
    ])

    # .buehne
    ss.add_rule(".buehne", [
        Declaration("position", "relative"),
        Declaration("background", "var(--buehne)"),
        Declaration("border-radius", "14px"),
        Declaration("overflow", "hidden"),
        Declaration("min-height", "520px"),
        Declaration("aspect-ratio", "16/11"),
    ])

    # .buehne canvas
    ss.add_rule(".buehne canvas", [
        Declaration("display", "block"),
        Declaration("width", "100%"),
        Declaration("height", "100%"),
    ])

    # .knoepfe
    ss.add_rule(".knoepfe", [
        Declaration("position", "absolute"),
        Declaration("top", "14px"),
        Declaration("right", "14px"),
        Declaration("display", "flex"),
        Declaration("gap", "8px"),
        Declaration("z-index", "2"),
    ])

    # button
    ss.add_rule("button", [
        Declaration("font", "inherit"),
        Declaration("font-size", "14px"),
        Declaration("font-weight", "650"),
        Declaration("padding", "9px 14px"),
        Declaration("border-radius", "9px"),
        Declaration("border", "1px solid var(--line)"),
        Declaration("background", "var(--panel)"),
        Declaration("color", "var(--text)"),
        Declaration("cursor", "pointer"),
    ])

    # button:hover
    ss.add_rule("button:hover", [
        Declaration("border-color", "var(--ac)"),
    ])

    # button[aria-pressed="true"]
    ss.add_rule('button[aria-pressed="true"]', [
        Declaration("background", "var(--ac)"),
        Declaration("border-color", "var(--ac)"),
        Declaration("color", "#fff"),
    ])

    # .karte
    ss.add_rule(".karte", [
        Declaration("background", "var(--panel)"),
        Declaration("border", "1px solid var(--line)"),
        Declaration("border-radius", "14px"),
        Declaration("padding", "20px"),
    ])

    # .karte h2
    ss.add_rule(".karte h2", [
        Declaration("font-size", "11px"),
        Declaration("font-weight", "700"),
        Declaration("letter-spacing", ".09em"),
        Declaration("text-transform", "uppercase"),
        Declaration("color", "var(--muted)"),
        Declaration("margin", "0 0 12px"),
    ])

    # .karte h3
    ss.add_rule(".karte h3", [
        Declaration("font-size", "23px"),
        Declaration("margin", "0 0 4px"),
        Declaration("letter-spacing", "-.02em"),
    ])

    # .karte .sub
    ss.add_rule(".karte .sub", [
        Declaration("color", "var(--muted)"),
        Declaration("margin", "0 0 18px"),
        Declaration("font-size", "14.5px"),
    ])

    # .feld
    ss.add_rule(".feld", [
        Declaration("border-top", "1px solid var(--line)"),
        Declaration("padding", "12px 0 0"),
        Declaration("margin", "0 0 12px"),
    ])

    # .feld dt
    ss.add_rule(".feld dt", [
        Declaration("font-size", "11px"),
        Declaration("font-weight", "700"),
        Declaration("letter-spacing", ".08em"),
        Declaration("text-transform", "uppercase"),
        Declaration("color", "var(--muted)"),
        Declaration("margin", "0 0 3px"),
    ])

    # .feld dd
    ss.add_rule(".feld dd", [
        Declaration("margin", "0"),
        Declaration("font-weight", "650"),
    ])

    # .blaettern
    ss.add_rule(".blaettern", [
        Declaration("display", "flex"),
        Declaration("gap", "8px"),
        Declaration("margin-top", "16px"),
    ])

    # .blaettern button
    ss.add_rule(".blaettern button", [
        Declaration("flex", "1"),
        Declaration("text-align", "center"),
        Declaration("line-height", "1.25"),
        Declaration("padding", "11px 8px"),
    ])

    # .legende
    ss.add_rule(".legende", [
        Declaration("display", "flex"),
        Declaration("gap", "22px"),
        Declaration("flex-wrap", "wrap"),
        Declaration("margin", "16px 0 0"),
        Declaration("font-size", "13.5px"),
        Declaration("color", "var(--muted)"),
    ])

    # .legende span
    ss.add_rule(".legende span", [
        Declaration("display", "inline-flex"),
        Declaration("align-items", "center"),
        Declaration("gap", "9px"),
    ])

    # .strich
    ss.add_rule(".strich", [
        Declaration("width", "30px"),
        Declaration("height", "0"),
        Declaration("border-top-width", "3px"),
        Declaration("border-top-style", "solid"),
        Declaration("display", "inline-block"),
    ])

    # .fuss
    ss.add_rule(".fuss", [
        Declaration("margin", "14px 0 0"),
        Declaration("font-size", "13px"),
        Declaration("color", "var(--muted)"),
        Declaration("max-width", "80ch"),
    ])

    # .fehler
    ss.add_rule(".fehler", [
        Declaration("padding", "40px"),
        Declaration("text-align", "center"),
        Declaration("color", "var(--muted)"),
    ])

    # a
    ss.add_rule("a", [
        Declaration("color", "var(--ac)"),
    ])

    return ss


def main() -> int:
    parser = argparse.ArgumentParser(description="Erzeugt 3d_5bc054.css")
    parser.add_argument("-o", "--output", required=True, help="Zieldatei")
    args = parser.parse_args()

    stylesheet = build_stylesheet()
    css = stylesheet.render()

    with open(args.output, "w", encoding="utf-8") as f:
        f.write(css)

    return 0


if __name__ == "__main__":
    sys.exit(main())
