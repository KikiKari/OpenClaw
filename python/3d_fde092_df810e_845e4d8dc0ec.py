#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "5e06a2acd86578a01698480c1354ff2efe201d98a4945a78969d7ce0e6664cf8", "source_sha256": "df810e57a80d8d0b364a91ae1da52d5056f614643a835d9891462fe38c86895f", "target_language": "python"}
# 3d_fde092.css — portiert nach python
# Quelle: css, Projects@abstractions:css/3d_fde092.css
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
"""
Generiert die CSS-Datei 3d_fde092.css strukturiert aus Python-Datenstrukturen.
"""

from __future__ import annotations
import argparse
import sys
from dataclasses import dataclass, field
from typing import List, Union


@dataclass
class Declaration:
    property: str
    value: str

    def to_css(self, indent: str = "") -> str:
        return f"{indent}{self.property}:{self.value}"


@dataclass
class Rule:
    selector: str
    declarations: List[Declaration] = field(default_factory=list)

    def to_css(self, indent: str = "") -> str:
        if not self.declarations:
            return ""
        lines = [f"{indent}{self.selector} {{"]
        for decl in self.declarations:
            lines.append(decl.to_css(indent + "  "))
        lines.append(f"{indent}}}")
        return "\n".join(lines)


@dataclass
class MediaQuery:
    condition: str
    rules: List[Rule] = field(default_factory=list)

    def to_css(self, indent: str = "") -> str:
        if not self.rules:
            return ""
        lines = [f"{indent}@media {self.condition} {{"]
        for rule in self.rules:
            lines.append(rule.to_css(indent + "  "))
        lines.append(f"{indent}}}")
        return "\n".join(lines)


@dataclass
class Stylesheet:
    rules: List[Rule] = field(default_factory=list)
    media_queries: List[MediaQuery] = field(default_factory=list)

    def to_css(self) -> str:
        parts = []
        for rule in self.rules:
            parts.append(rule.to_css())
        for mq in self.media_queries:
            parts.append(mq.to_css())
        return "\n\n".join(parts)


def build_stylesheet() -> Stylesheet:
    ss = Stylesheet()

    # :root
    ss.rules.append(Rule(":root", [
        Declaration("--bg", "#fbfaf7"),
        Declaration("--panel", "#fff"),
        Declaration("--line", "#e6e3dc"),
        Declaration("--text", "#16191d"),
        Declaration("--muted", "#5f6773"),
        Declaration("--ac", "#5b5bd6"),
        Declaration("--buehne", "#0e1420"),
        Declaration("--buehne-line", "#1d2739"),
        Declaration("color-scheme", "light"),
    ]))

    # Dark mode media query
    dark_mq = MediaQuery("(prefers-color-scheme: dark)")
    dark_mq.rules.append(Rule(":root", [
        Declaration("--bg", "#0f1115"),
        Declaration("--panel", "#171a21"),
        Declaration("--line", "#262b36"),
        Declaration("--text", "#f2f4f8"),
        Declaration("--muted", "#9aa3b2"),
        Declaration("color-scheme", "dark"),
    ]))
    ss.media_queries.append(dark_mq)

    # Universal selector
    ss.rules.append(Rule("*", [
        Declaration("box-sizing", "border-box"),
    ]))

    # body
    ss.rules.append(Rule("body", [
        Declaration("margin", "0"),
        Declaration("background", "var(--bg)"),
        Declaration("color", "var(--text)"),
        Declaration("font", '15px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif'),
    ]))

    # .wrap
    ss.rules.append(Rule(".wrap", [
        Declaration("max-width", "1240px"),
        Declaration("margin", "0 auto"),
        Declaration("padding", "34px 22px 60px"),
    ]))

    # .technik
    ss.rules.append(Rule(".technik", [
        Declaration("font-size", "12px"),
        Declaration("font-weight", "700"),
        Declaration("letter-spacing", ".1em"),
        Declaration("text-transform", "uppercase"),
        Declaration("color", "var(--ac)"),
        Declaration("margin", "0 0 10px"),
    ]))

    # h1
    ss.rules.append(Rule("h1", [
        Declaration("font-size", "clamp(30px,5vw,52px)"),
        Declaration("line-height", "1.05"),
        Declaration("margin", "0 0 14px"),
        Declaration("letter-spacing", "-.03em"),
    ]))

    # .lede
    ss.rules.append(Rule(".lede", [
        Declaration("font-size", "16.5px"),
        Declaration("color", "var(--muted)"),
        Declaration("max-width", "62ch"),
        Declaration("margin", "0 0 26px"),
    ]))

    # .raster
    ss.rules.append(Rule(".raster", [
        Declaration("display", "grid"),
        Declaration("grid-template-columns", "minmax(0,1fr) 288px"),
        Declaration("gap", "18px"),
        Declaration("align-items", "start"),
    ]))

    # .raster responsive
    mq_raster = MediaQuery("(max-width:880px)")
    mq_raster.rules.append(Rule(".raster", [
        Declaration("grid-template-columns", "1fr"),
    ]))
    ss.media_queries.append(mq_raster)

    # .buehne
    ss.rules.append(Rule(".buehne", [
        Declaration("position", "relative"),
        Declaration("background", "var(--buehne)"),
        Declaration("border-radius", "14px"),
        Declaration("overflow", "hidden"),
        Declaration("min-height", "520px"),
        Declaration("aspect-ratio", "16/11"),
    ]))

    # .buehne canvas
    ss.rules.append(Rule(".buehne canvas", [
        Declaration("display", "block"),
        Declaration("width", "100%"),
        Declaration("height", "100%"),
    ]))

    # .knoepfe
    ss.rules.append(Rule(".knoepfe", [
        Declaration("position", "absolute"),
        Declaration("top", "14px"),
        Declaration("right", "14px"),
        Declaration("display", "flex"),
        Declaration("gap", "8px"),
        Declaration("z-index", "2"),
    ]))

    # button
    ss.rules.append(Rule("button", [
        Declaration("font", "inherit"),
        Declaration("font-size", "14px"),
        Declaration("font-weight", "650"),
        Declaration("padding", "9px 14px"),
        Declaration("border-radius", "9px"),
        Declaration("border", "1px solid var(--line)"),
        Declaration("background", "var(--panel)"),
        Declaration("color", "var(--text)"),
        Declaration("cursor", "pointer"),
    ]))

    # button:hover
    ss.rules.append(Rule("button:hover", [
        Declaration("border-color", "var(--ac)"),
    ]))

    # button[aria-pressed="true"]
    ss.rules.append(Rule('button[aria-pressed="true"]', [
        Declaration("background", "var(--ac)"),
        Declaration("border-color", "var(--ac)"),
        Declaration("color", "#fff"),
    ]))

    # .karte
    ss.rules.append(Rule(".karte", [
        Declaration("background", "var(--panel)"),
        Declaration("border", "1px solid var(--line)"),
        Declaration("border-radius", "14px"),
        Declaration("padding", "20px"),
    ]))

    # .karte h2
    ss.rules.append(Rule(".karte h2", [
        Declaration("font-size", "11px"),
        Declaration("font-weight", "700"),
        Declaration("letter-spacing", ".09em"),
        Declaration("text-transform", "uppercase"),
        Declaration("color", "var(--muted)"),
        Declaration("margin", "0 0 12px"),
    ]))

    # .karte h3
    ss.rules.append(Rule(".karte h3", [
        Declaration("font-size", "23px"),
        Declaration("margin", "0 0 4px"),
        Declaration("letter-spacing", "-.02em"),
    ]))

    # .karte .sub
    ss.rules.append(Rule(".karte .sub", [
        Declaration("color", "var(--muted)"),
        Declaration("margin", "0 0 18px"),
        Declaration("font-size", "14.5px"),
    ]))

    # .feld
    ss.rules.append(Rule(".feld", [
        Declaration("border-top", "1px solid var(--line)"),
        Declaration("padding", "12px 0 0"),
        Declaration("margin", "0 0 12px"),
    ]))

    # .feld dt
    ss.rules.append(Rule(".feld dt", [
        Declaration("font-size", "11px"),
        Declaration("font-weight", "700"),
        Declaration("letter-spacing", ".08em"),
        Declaration("text-transform", "uppercase"),
        Declaration("color", "var(--muted)"),
        Declaration("margin", "0 0 3px"),
    ]))

    # .feld dd
    ss.rules.append(Rule(".feld dd", [
        Declaration("margin", "0"),
        Declaration("font-weight", "650"),
    ]))

    # .blaettern
    ss.rules.append(Rule(".blaettern", [
        Declaration("display", "flex"),
        Declaration("gap", "8px"),
        Declaration("margin-top", "16px"),
    ]))

    # .blaettern button
    ss.rules.append(Rule(".blaettern button", [
        Declaration("flex", "1"),
        Declaration("text-align", "center"),
        Declaration("line-height", "1.25"),
        Declaration("padding", "11px 8px"),
    ]))

    # .legende
    ss.rules.append(Rule(".legende", [
        Declaration("display", "flex"),
        Declaration("gap", "22px"),
        Declaration("flex-wrap", "wrap"),
        Declaration("margin", "16px 0 0"),
        Declaration("font-size", "13.5px"),
        Declaration("color", "var(--muted)"),
    ]))

    # .legende span
    ss.rules.append(Rule(".legende span", [
        Declaration("display", "inline-flex"),
        Declaration("align-items", "center"),
        Declaration("gap", "9px"),
    ]))

    # .strich
    ss.rules.append(Rule(".strich", [
        Declaration("width", "30px"),
        Declaration("height", "0"),
        Declaration("border-top-width", "3px"),
        Declaration("border-top-style", "solid"),
        Declaration("display", "inline-block"),
    ]))

    # .fuss
    ss.rules.append(Rule(".fuss", [
        Declaration("margin", "14px 0 0"),
        Declaration("font-size", "13px"),
        Declaration("color", "var(--muted)"),
        Declaration("max-width", "80ch"),
    ]))

    # .fehler
    ss.rules.append(Rule(".fehler", [
        Declaration("padding", "40px"),
        Declaration("text-align", "center"),
        Declaration("color", "var(--muted)"),
    ]))

    # a
    ss.rules.append(Rule("a", [
        Declaration("color", "var(--ac)"),
    ]))

    return ss


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Erzeugt die CSS-Datei 3d_fde092.css aus strukturierten Daten."
    )
    parser.add_argument(
        "output",
        nargs="?",
        default="3d_fde092.css",
        help="Zieldatei (Standard: 3d_fde092.css)",
    )
    args = parser.parse_args()

    stylesheet = build_stylesheet()
    css_output = stylesheet.to_css()

    # Header-Kommentar hinzufügen
    header = (
        "/* abstraction-provenance: {\"artifact_sha256\": "
        "\"2c65337235b341844036f2debc842aa8b88c77586f8dc3af5acb3a852f0e9057\", "
        "\"source_sha256\": \"fde0925c6da9f2674781482e5d06631c48818efbac6d63d45e764a139fc3bdf4\", "
        "\"target_language\": \"css\"} */\n"
        "/* 3d.html — portiert nach css */\n"
        "/* Quelle: html, Projects@secret-vault-public:public/3d.html */\n"
        "/* Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py */\n"
    )

    try:
        with open(args.output, "w", encoding="utf-8") as f:
            f.write(header + "\n" + css_output + "\n")
    except OSError as e:
        print(f"Fehler beim Schreiben von {args.output}: {e}", file=sys.stderr)
        return 1

    print(f"CSS geschrieben nach {args.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
