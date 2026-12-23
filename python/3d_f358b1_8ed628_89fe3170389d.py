#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "cb0ba32e22c7f52e769f68a9bb3147be225a67d1e5d69ce6a8635ab95c4cbe28", "source_sha256": "8ed6289e8d1c0fa01f8cf209f2340371d958291a22699623bc6eaab25b8994fc", "target_language": "python"}
# 3d_f358b1.css — portiert nach python
# Quelle: css, Projects@abstractions:css/3d_f358b1.css
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
"""
Generiert die CSS-Datei 3d_f358b1.css strukturiert aus Python-Datenstrukturen.
"""

from __future__ import annotations
import argparse
import sys
from dataclasses import dataclass, field
from typing import List, Optional, Union


@dataclass
class Property:
    name: str
    value: str

    def css(self, indent: str) -> str:
        return f"{indent}{self.name}:{self.value};"


@dataclass
class Rule:
    selector: str
    properties: List[Property] = field(default_factory=list)
    children: List["Rule"] = field(default_factory=list)

    def css(self, indent: str = "") -> str:
        lines = [f"{indent}{self.selector} {{"]
        child_indent = indent + "  "
        for prop in self.properties:
            lines.append(prop.css(child_indent))
        for child in self.children:
            lines.append(child.css(child_indent))
        lines.append(f"{indent}}}")
        return "\n".join(lines)


@dataclass
class MediaQuery:
    condition: str
    rules: List[Rule] = field(default_factory=list)

    def css(self, indent: str = "") -> str:
        lines = [f"{indent}@media {self.condition} {{"]
        child_indent = indent + "  "
        for rule in self.rules:
            lines.append(rule.css(child_indent))
        lines.append(f"{indent}}}")
        return "\n".join(lines)


@dataclass
class Stylesheet:
    rules: List[Rule] = field(default_factory=list)
    media_queries: List[MediaQuery] = field(default_factory=list)
    header_comments: List[str] = field(default_factory=list)

    def css(self) -> str:
        parts = []
        for comment in self.header_comments:
            parts.append(comment)
        for rule in self.rules:
            parts.append(rule.css())
        for mq in self.media_queries:
            parts.append(mq.css())
        return "\n\n".join(parts) + "\n"


def build_stylesheet() -> Stylesheet:
    ss = Stylesheet()

    ss.header_comments = [
        "/* abstraction-provenance: {\"artifact_sha256\": \"b5fed5a8788a1a0f2f20874eb7e1ad11fcaeac7a72fb5d0b60c5da8f093ebea6\", \"source_sha256\": \"f358b11a77df0b448606016b4bebe36f1bbeb63039d30369ebe5c1689f0faff9\", \"target_language\": \"css\"} */",
        "/* 3d.html — portiert nach css */",
        "/* Quelle: html, Projects@Telegram-Monitor:public/3d.html */",
        "/* Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py */",
    ]

    # :root
    root = Rule(":root", properties=[
        Property("--bg", "#fbfaf7"),
        Property("--panel", "#fff"),
        Property("--line", "#e6e3dc"),
        Property("--text", "#16191d"),
        Property("--muted", "#5f6773"),
        Property("--ac", "#2481cc"),
        Property("--buehne", "#0e1420"),
        Property("--buehne-line", "#1d2739"),
        Property("color-scheme", "light"),
    ])
    ss.rules.append(root)

    # @media (prefers-color-scheme: dark)
    dark_root = Rule(":root", properties=[
        Property("--bg", "#0f1115"),
        Property("--panel", "#171a21"),
        Property("--line", "#262b36"),
        Property("--text", "#f2f4f8"),
        Property("--muted", "#9aa3b2"),
        Property("color-scheme", "dark"),
    ])
    ss.media_queries.append(MediaQuery("(prefers-color-scheme: dark)", rules=[dark_root]))

    # *
    ss.rules.append(Rule("*", properties=[
        Property("box-sizing", "border-box"),
    ]))

    # body
    ss.rules.append(Rule("body", properties=[
        Property("margin", "0"),
        Property("background", "var(--bg)"),
        Property("color", "var(--text)"),
        Property("font", "15px/1.55 -apple-system,BlinkMacSystemFont,\"Segoe UI\",Roboto,sans-serif"),
    ]))

    # .wrap
    ss.rules.append(Rule(".wrap", properties=[
        Property("max-width", "1240px"),
        Property("margin", "0 auto"),
        Property("padding", "34px 22px 60px"),
    ]))

    # .technik
    ss.rules.append(Rule(".technik", properties=[
        Property("font-size", "12px"),
        Property("font-weight", "700"),
        Property("letter-spacing", ".1em"),
        Property("text-transform", "uppercase"),
        Property("color", "var(--ac)"),
        Property("margin", "0 0 10px"),
    ]))

    # h1
    ss.rules.append(Rule("h1", properties=[
        Property("font-size", "clamp(30px,5vw,52px)"),
        Property("line-height", "1.05"),
        Property("margin", "0 0 14px"),
        Property("letter-spacing", "-.03em"),
    ]))

    # .lede
    ss.rules.append(Rule(".lede", properties=[
        Property("font-size", "16.5px"),
        Property("color", "var(--muted)"),
        Property("max-width", "62ch"),
        Property("margin", "0 0 26px"),
    ]))

    # .raster
    ss.rules.append(Rule(".raster", properties=[
        Property("display", "grid"),
        Property("grid-template-columns", "minmax(0,1fr) 288px"),
        Property("gap", "18px"),
        Property("align-items", "start"),
    ]))

    # @media (max-width: 880px)
    raster_mobile = Rule(".raster", properties=[
        Property("grid-template-columns", "1fr"),
    ])
    ss.media_queries.append(MediaQuery("(max-width: 880px)", rules=[raster_mobile]))

    # .buehne
    ss.rules.append(Rule(".buehne", properties=[
        Property("position", "relative"),
        Property("background", "var(--buehne)"),
        Property("border-radius", "14px"),
        Property("overflow", "hidden"),
        Property("min-height", "520px"),
        Property("aspect-ratio", "16/11"),
    ]))

    # .buehne canvas
    ss.rules.append(Rule(".buehne canvas", properties=[
        Property("display", "block"),
        Property("width", "100%"),
        Property("height", "100%"),
    ]))

    # .knoepfe
    ss.rules.append(Rule(".knoepfe", properties=[
        Property("position", "absolute"),
        Property("top", "14px"),
        Property("right", "14px"),
        Property("display", "flex"),
        Property("gap", "8px"),
        Property("z-index", "2"),
    ]))

    # button
    ss.rules.append(Rule("button", properties=[
        Property("font", "inherit"),
        Property("font-size", "14px"),
        Property("font-weight", "650"),
        Property("padding", "9px 14px"),
        Property("border-radius", "9px"),
        Property("border", "1px solid var(--line)"),
        Property("background", "var(--panel)"),
        Property("color", "var(--text)"),
        Property("cursor", "pointer"),
    ]))

    # button:hover
    ss.rules.append(Rule("button:hover", properties=[
        Property("border-color", "var(--ac)"),
    ]))

    # button[aria-pressed="true"]
    ss.rules.append(Rule("button[aria-pressed=\"true\"]", properties=[
        Property("background", "var(--ac)"),
        Property("border-color", "var(--ac)"),
        Property("color", "#fff"),
    ]))

    # .karte
    ss.rules.append(Rule(".karte", properties=[
        Property("background", "var(--panel)"),
        Property("border", "1px solid var(--line)"),
        Property("border-radius", "14px"),
        Property("padding", "20px"),
    ]))

    # .karte h2
    ss.rules.append(Rule(".karte h2", properties=[
        Property("font-size", "11px"),
        Property("font-weight", "700"),
        Property("letter-spacing", ".09em"),
        Property("text-transform", "uppercase"),
        Property("color", "var(--muted)"),
        Property("margin", "0 0 12px"),
    ]))

    # .karte h3
    ss.rules.append(Rule(".karte h3", properties=[
        Property("font-size", "23px"),
        Property("margin", "0 0 4px"),
        Property("letter-spacing", "-.02em"),
    ]))

    # .karte .sub
    ss.rules.append(Rule(".karte .sub", properties=[
        Property("color", "var(--muted)"),
        Property("margin", "0 0 18px"),
        Property("font-size", "14.5px"),
    ]))

    # .feld
    ss.rules.append(Rule(".feld", properties=[
        Property("border-top", "1px solid var(--line)"),
        Property("padding", "12px 0 0"),
        Property("margin", "0 0 12px"),
    ]))

    # .feld dt
    ss.rules.append(Rule(".feld dt", properties=[
        Property("font-size", "11px"),
        Property("font-weight", "700"),
        Property("letter-spacing", ".08em"),
        Property("text-transform", "uppercase"),
        Property("color", "var(--muted)"),
        Property("margin", "0 0 3px"),
    ]))

    # .feld dd
    ss.rules.append(Rule(".feld dd", properties=[
        Property("margin", "0"),
        Property("font-weight", "650"),
    ]))

    # .blaettern
    ss.rules.append(Rule(".blaettern", properties=[
        Property("display", "flex"),
        Property("gap", "8px"),
        Property("margin-top", "16px"),
    ]))

    # .blaettern button
    ss.rules.append(Rule(".blaettern button", properties=[
        Property("flex", "1"),
        Property("text-align", "center"),
        Property("line-height", "1.25"),
        Property("padding", "11px 8px"),
    ]))

    # .legende
    ss.rules.append(Rule(".legende", properties=[
        Property("display", "flex"),
        Property("gap", "22px"),
        Property("flex-wrap", "wrap"),
        Property("margin", "16px 0 0"),
        Property("font-size", "13.5px"),
        Property("color", "var(--muted)"),
    ]))

    # .legende span
    ss.rules.append(Rule(".legende span", properties=[
        Property("display", "inline-flex"),
        Property("align-items", "center"),
        Property("gap", "9px"),
    ]))

    # .strich
    ss.rules.append(Rule(".strich", properties=[
        Property("width", "30px"),
        Property("height", "0"),
        Property("border-top-width", "3px"),
        Property("border-top-style", "solid"),
        Property("display", "inline-block"),
    ]))

    # .fuss
    ss.rules.append(Rule(".fuss", properties=[
        Property("margin", "14px 0 0"),
        Property("font-size", "13px"),
        Property("color", "var(--muted)"),
        Property("max-width", "80ch"),
    ]))

    # .fehler
    ss.rules.append(Rule(".fehler", properties=[
        Property("padding", "40px"),
        Property("text-align", "center"),
        Property("color", "var(--muted)"),
    ]))

    # a
    ss.rules.append(Rule("a", properties=[
        Property("color", "var(--ac)"),
    ]))

    return ss


def main() -> int:
    parser = argparse.ArgumentParser(description="Generiere 3d_f358b1.css")
    parser.add_argument("-o", "--output", required=True, help="Zieldatei")
    args = parser.parse_args()

    stylesheet = build_stylesheet()
    css_output = stylesheet.css()

    with open(args.output, "w", encoding="utf-8") as f:
        f.write(css_output)

    return 0


if __name__ == "__main__":
    sys.exit(main())
