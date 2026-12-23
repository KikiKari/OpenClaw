#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "c5ffa595693be10eb21d44027e5a067470b79799378a0a22f0f17cbd7e76e770", "source_sha256": "c68034c85ce14f18292f1162828a6ecd1766818c4fcd0a7a0db8737a45528f27", "target_language": "python"}
# 3d_5ebda0.css — portiert nach python
# Quelle: css, Projects@abstractions:css/3d_5ebda0.css
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
"""
Generiert die CSS-Datei 3d_5ebda0.css strukturiert aus Python-Datenstrukturen.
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

    def css(self, indent: str = "") -> str:
        return f"{indent}{self.name}:{self.value};"


@dataclass
class Rule:
    selector: str
    properties: List[Property] = field(default_factory=list)
    children: List["Rule"] = field(default_factory=list)

    def add_prop(self, name: str, value: str) -> "Rule":
        self.properties.append(Property(name, value))
        return self

    def add_child(self, child: "Rule") -> "Rule":
        self.children.append(child)
        return self

    def css(self, indent: str = "") -> str:
        lines = []
        if self.properties:
            lines.append(f"{indent}{self.selector} {{")
            for prop in self.properties:
                lines.append(prop.css(indent + "  "))
            lines.append(f"{indent}}}")
        for child in self.children:
            lines.append(child.css(indent))
        return "\n".join(lines)


@dataclass
class MediaQuery:
    condition: str
    rules: List[Rule] = field(default_factory=list)

    def add_rule(self, rule: Rule) -> "MediaQuery":
        self.rules.append(rule)
        return self

    def css(self, indent: str = "") -> str:
        lines = [f"{indent}@media {self.condition} {{"]
        for rule in self.rules:
            lines.append(rule.css(indent + "  "))
        lines.append(f"{indent}}}")
        return "\n".join(lines)


@dataclass
class Stylesheet:
    rules: List[Union[Rule, MediaQuery]] = field(default_factory=list)
    header_comments: List[str] = field(default_factory=list)

    def add_rule(self, rule: Rule) -> "Stylesheet":
        self.rules.append(rule)
        return self

    def add_media(self, media: MediaQuery) -> "Stylesheet":
        self.rules.append(media)
        return self

    def css(self) -> str:
        lines = []
        for comment in self.header_comments:
            lines.append(comment)
        for item in self.rules:
            lines.append(item.css())
        return "\n".join(lines)


def build_stylesheet() -> Stylesheet:
    ss = Stylesheet()
    ss.header_comments = [
        "/* abstraction-provenance: {\"artifact_sha256\": \"b3690f4550f653ea3353aa8abe80e84390f2317f17e4c79709bb6f130450ae5f\", \"source_sha256\": \"5ebda0c91861b9d8d2ae99f5398be5d1575d3455820afa453f98b6f6cb14312f\", \"target_language\": \"css\"} */",
        "/* 3d.html — portiert nach css */",
        "/* Quelle: html, Projects@Program-Derivation:public/3d.html */",
        "/* Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py */",
    ]

    # :root
    root = Rule(":root")
    root.add_prop("--bg", "#fbfaf7") \
        .add_prop("--panel", "#fff") \
        .add_prop("--line", "#e6e3dc") \
        .add_prop("--text", "#16191d") \
        .add_prop("--muted", "#5f6773") \
        .add_prop("--ac", "#6d5bd0") \
        .add_prop("--buehne", "#0e1420") \
        .add_prop("--buehne-line", "#1d2739") \
        .add_prop("color-scheme", "light")
    ss.add_rule(root)

    # Dark mode media query
    dark_media = MediaQuery("(prefers-color-scheme: dark)")
    dark_root = Rule(":root")
    dark_root.add_prop("--bg", "#0f1115") \
        .add_prop("--panel", "#171a21") \
        .add_prop("--line", "#262b36") \
        .add_prop("--text", "#f2f4f8") \
        .add_prop("--muted", "#9aa3b2") \
        .add_prop("color-scheme", "dark")
    dark_media.add_rule(dark_root)
    ss.add_media(dark_media)

    # Universal selector
    ss.add_rule(Rule("*").add_prop("box-sizing", "border-box"))

    # body
    ss.add_rule(Rule("body")
        .add_prop("margin", "0")
        .add_prop("background", "var(--bg)")
        .add_prop("color", "var(--text)")
        .add_prop("font", "15px/1.55 -apple-system,BlinkMacSystemFont,\"Segoe UI\",Roboto,sans-serif"))

    # .wrap
    ss.add_rule(Rule(".wrap")
        .add_prop("max-width", "1240px")
        .add_prop("margin", "0 auto")
        .add_prop("padding", "34px 22px 60px"))

    # .technik
    ss.add_rule(Rule(".technik")
        .add_prop("font-size", "12px")
        .add_prop("font-weight", "700")
        .add_prop("letter-spacing", ".1em")
        .add_prop("text-transform", "uppercase")
        .add_prop("color", "var(--ac)")
        .add_prop("margin", "0 0 10px"))

    # h1
    ss.add_rule(Rule("h1")
        .add_prop("font-size", "clamp(30px,5vw,52px)")
        .add_prop("line-height", "1.05")
        .add_prop("margin", "0 0 14px")
        .add_prop("letter-spacing", "-.03em"))

    # .lede
    ss.add_rule(Rule(".lede")
        .add_prop("font-size", "16.5px")
        .add_prop("color", "var(--muted)")
        .add_prop("max-width", "62ch")
        .add_prop("margin", "0 0 26px"))

    # .raster
    ss.add_rule(Rule(".raster")
        .add_prop("display", "grid")
        .add_prop("grid-template-columns", "minmax(0,1fr) 288px")
        .add_prop("gap", "18px")
        .add_prop("align-items", "start"))

    # .raster media query
    raster_media = MediaQuery("(max-width:880px)")
    raster_media.add_rule(Rule(".raster").add_prop("grid-template-columns", "1fr"))
    ss.add_media(raster_media)

    # .buehne
    ss.add_rule(Rule(".buehne")
        .add_prop("position", "relative")
        .add_prop("background", "var(--buehne)")
        .add_prop("border-radius", "14px")
        .add_prop("overflow", "hidden")
        .add_prop("min-height", "520px")
        .add_prop("aspect-ratio", "16/11"))

    # .buehne canvas
    ss.add_rule(Rule(".buehne canvas")
        .add_prop("display", "block")
        .add_prop("width", "100%")
        .add_prop("height", "100%"))

    # .knoepfe
    ss.add_rule(Rule(".knoepfe")
        .add_prop("position", "absolute")
        .add_prop("top", "14px")
        .add_prop("right", "14px")
        .add_prop("display", "flex")
        .add_prop("gap", "8px")
        .add_prop("z-index", "2"))

    # button
    btn = Rule("button")
    btn.add_prop("font", "inherit") \
       .add_prop("font-size", "14px") \
       .add_prop("font-weight", "650") \
       .add_prop("padding", "9px 14px") \
       .add_prop("border-radius", "9px") \
       .add_prop("border", "1px solid var(--line)") \
       .add_prop("background", "var(--panel)") \
       .add_prop("color", "var(--text)") \
       .add_prop("cursor", "pointer")
    ss.add_rule(btn)

    # button:hover
    ss.add_rule(Rule("button:hover").add_prop("border-color", "var(--ac)"))

    # button[aria-pressed="true"]
    ss.add_rule(Rule("button[aria-pressed=\"true\"]")
        .add_prop("background", "var(--ac)")
        .add_prop("border-color", "var(--ac)")
        .add_prop("color", "#fff"))

    # .karte
    ss.add_rule(Rule(".karte")
        .add_prop("background", "var(--panel)")
        .add_prop("border", "1px solid var(--line)")
        .add_prop("border-radius", "14px")
        .add_prop("padding", "20px"))

    # .karte h2
    ss.add_rule(Rule(".karte h2")
        .add_prop("font-size", "11px")
        .add_prop("font-weight", "700")
        .add_prop("letter-spacing", ".09em")
        .add_prop("text-transform", "uppercase")
        .add_prop("color", "var(--muted)")
        .add_prop("margin", "0 0 12px"))

    # .karte h3
    ss.add_rule(Rule(".karte h3")
        .add_prop("font-size", "23px")
        .add_prop("margin", "0 0 4px")
        .add_prop("letter-spacing", "-.02em"))

    # .karte .sub
    ss.add_rule(Rule(".karte .sub")
        .add_prop("color", "var(--muted)")
        .add_prop("margin", "0 0 18px")
        .add_prop("font-size", "14.5px"))

    # .feld
    ss.add_rule(Rule(".feld")
        .add_prop("border-top", "1px solid var(--line)")
        .add_prop("padding", "12px 0 0")
        .add_prop("margin", "0 0 12px"))

    # .feld dt
    ss.add_rule(Rule(".feld dt")
        .add_prop("font-size", "11px")
        .add_prop("font-weight", "700")
        .add_prop("letter-spacing", ".08em")
        .add_prop("text-transform", "uppercase")
        .add_prop("color", "var(--muted)")
        .add_prop("margin", "0 0 3px"))

    # .feld dd
    ss.add_rule(Rule(".feld dd")
        .add_prop("margin", "0")
        .add_prop("font-weight", "650"))

    # .blaettern
    ss.add_rule(Rule(".blaettern")
        .add_prop("display", "flex")
        .add_prop("gap", "8px")
        .add_prop("margin-top", "16px"))

    # .blaettern button
    ss.add_rule(Rule(".blaettern button")
        .add_prop("flex", "1")
        .add_prop("text-align", "center")
        .add_prop("line-height", "1.25")
        .add_prop("padding", "11px 8px"))

    # .legende
    ss.add_rule(Rule(".legende")
        .add_prop("display", "flex")
        .add_prop("gap", "22px")
        .add_prop("flex-wrap", "wrap")
        .add_prop("margin", "16px 0 0")
        .add_prop("font-size", "13.5px")
        .add_prop("color", "var(--muted)"))

    # .legende span
    ss.add_rule(Rule(".legende span")
        .add_prop("display", "inline-flex")
        .add_prop("align-items", "center")
        .add_prop("gap", "9px"))

    # .strich
    ss.add_rule(Rule(".strich")
        .add_prop("width", "30px")
        .add_prop("height", "0")
        .add_prop("border-top-width", "3px")
        .add_prop("border-top-style", "solid")
        .add_prop("display", "inline-block"))

    # .fuss
    ss.add_rule(Rule(".fuss")
        .add_prop("margin", "14px 0 0")
        .add_prop("font-size", "13px")
        .add_prop("color", "var(--muted)")
        .add_prop("max-width", "80ch"))

    # .fehler
    ss.add_rule(Rule(".fehler")
        .add_prop("padding", "40px")
        .add_prop("text-align", "center")
        .add_prop("color", "var(--muted)"))

    # a
    ss.add_rule(Rule("a").add_prop("color", "var(--ac)"))

    return ss


def main() -> int:
    parser = argparse.ArgumentParser(description="Generiere 3d_5ebda0.css")
    parser.add_argument("-o", "--output", required=True, help="Zieldatei")
    args = parser.parse_args()

    stylesheet = build_stylesheet()
    css_output = stylesheet.css()

    try:
        with open(args.output, "w", encoding="utf-8") as f:
            f.write(css_output)
    except OSError as e:
        print(f"Fehler beim Schreiben: {e}", file=sys.stderr)
        return 1

    return 0


if __name__ == "__main__":
    sys.exit(main())
