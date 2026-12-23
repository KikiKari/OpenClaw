#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "4858c2ba052bcae96154f4bc6ff2235525cae0b9eaf46289427a68d22c876692", "source_sha256": "31e18d74b1c462bda9c33e8e845a4b3444fae636e3200b1b12adf681df11bd18", "target_language": "python"}
# 3d_b9a6d1.css — portiert nach python
# Quelle: css, Projects@abstractions:css/3d_b9a6d1.css
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
"""
Generiert die CSS-Datei 3d_b9a6d1.css strukturiert aus Python-Datenstrukturen.
"""

from __future__ import annotations
import argparse
import sys
from dataclasses import dataclass, field
from typing import Any


@dataclass
class Rule:
    """Einzelne CSS-Regel: Selektor + Deklarationen."""
    selector: str
    declarations: dict[str, str] = field(default_factory=dict)

    def add(self, prop: str, value: str) -> Rule:
        self.declarations[prop] = value
        return self

    def to_css(self, indent: int = 0) -> str:
        pad = "  " * indent
        if not self.declarations:
            return ""
        decl_lines = "\n".join(f"{pad}  {k}:{v};" for k, v in self.declarations.items())
        return f"{pad}{self.selector} {{\n{decl_lines}\n{pad}}}"


@dataclass
class MediaQuery:
    """@media-Block mit eingebetteten Regeln."""
    condition: str
    rules: list[Rule] = field(default_factory=list)

    def add_rule(self, rule: Rule) -> MediaQuery:
        self.rules.append(rule)
        return self

    def to_css(self, indent: int = 0) -> str:
        pad = "  " * indent
        inner = "\n".join(r.to_css(indent + 1) for r in self.rules)
        return f"{pad}@media {self.condition} {{\n{inner}\n{pad}}}"


@dataclass
class Stylesheet:
    """Gesamtes Stylesheet: Root-Regeln + Media-Queries."""
    root_rules: list[Rule] = field(default_factory=list)
    media_queries: list[MediaQuery] = field(default_factory=list)

    def add_root_rule(self, rule: Rule) -> Stylesheet:
        self.root_rules.append(rule)
        return self

    def add_media(self, mq: MediaQuery) -> Stylesheet:
        self.media_queries.append(mq)
        return self

    def to_css(self) -> str:
        parts = [r.to_css() for r in self.root_rules]
        parts.extend(mq.to_css() for mq in self.media_queries)
        return "\n\n".join(parts)


def build_stylesheet() -> Stylesheet:
    ss = Stylesheet()

    # :root — Light-Theme Variablen
    root = Rule(":root")
    root.add("--bg", "#fbfaf7") \
        .add("--panel", "#fff") \
        .add("--line", "#e6e3dc") \
        .add("--text", "#16191d") \
        .add("--muted", "#5f6773") \
        .add("--ac", "#f5654a") \
        .add("--buehne", "#0e1420") \
        .add("--buehne-line", "#1d2739") \
        .add("color-scheme", "light")
    ss.add_root_rule(root)

    # * — Box-Sizing
    ss.add_root_rule(Rule("*").add("box-sizing", "border-box"))

    # body
    ss.add_root_rule(Rule("body").add("margin", "0")
        .add("background", "var(--bg)")
        .add("color", "var(--text)")
        .add("font", '15px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif'))

    # .wrap
    ss.add_root_rule(Rule(".wrap").add("max-width", "1240px")
        .add("margin", "0 auto")
        .add("padding", "34px 22px 60px"))

    # .technik
    ss.add_root_rule(Rule(".technik").add("font-size", "12px")
        .add("font-weight", "700")
        .add("letter-spacing", ".1em")
        .add("text-transform", "uppercase")
        .add("color", "var(--ac)")
        .add("margin", "0 0 10px"))

    # h1
    ss.add_root_rule(Rule("h1").add("font-size", "clamp(30px,5vw,52px)")
        .add("line-height", "1.05")
        .add("margin", "0 0 14px")
        .add("letter-spacing", "-.03em"))

    # .lede
    ss.add_root_rule(Rule(".lede").add("font-size", "16.5px")
        .add("color", "var(--muted)")
        .add("max-width", "62ch")
        .add("margin", "0 0 26px"))

    # .raster
    ss.add_root_rule(Rule(".raster").add("display", "grid")
        .add("grid-template-columns", "minmax(0,1fr) 288px")
        .add("gap", "18px")
        .add("align-items", "start"))

    # .buehne
    ss.add_root_rule(Rule(".buehne").add("position", "relative")
        .add("background", "var(--buehne)")
        .add("border-radius", "14px")
        .add("overflow", "hidden")
        .add("min-height", "520px")
        .add("aspect-ratio", "16/11"))

    # .buehne canvas
    ss.add_root_rule(Rule(".buehne canvas").add("display", "block")
        .add("width", "100%")
        .add("height", "100%"))

    # .knoepfe
    ss.add_root_rule(Rule(".knoepfe").add("position", "absolute")
        .add("top", "14px")
        .add("right", "14px")
        .add("display", "flex")
        .add("gap", "8px")
        .add("z-index", "2"))

    # button (Basis)
    btn = Rule("button")
    btn.add("font", "inherit")
    btn.add("font-size", "14px")
    btn.add("font-weight", "650")
    btn.add("padding", "9px 14px")
    btn.add("border-radius", "9px")
    btn.add("border", "1px solid var(--line)")
    btn.add("background", "var(--panel)")
    btn.add("color", "var(--text)")
    btn.add("cursor", "pointer")
    ss.add_root_rule(btn)

    # button:hover
    ss.add_root_rule(Rule("button:hover").add("border-color", "var(--ac)"))

    # button[aria-pressed="true"]
    ss.add_root_rule(Rule('button[aria-pressed="true"]').add("background", "var(--ac)")
        .add("border-color", "var(--ac)")
        .add("color", "#fff"))

    # .karte
    ss.add_root_rule(Rule(".karte").add("background", "var(--panel)")
        .add("border", "1px solid var(--line)")
        .add("border-radius", "14px")
        .add("padding", "20px"))

    # .karte h2
    ss.add_root_rule(Rule(".karte h2").add("font-size", "11px")
        .add("font-weight", "700")
        .add("letter-spacing", ".09em")
        .add("text-transform", "uppercase")
        .add("color", "var(--muted)")
        .add("margin", "0 0 12px"))

    # .karte h3
    ss.add_root_rule(Rule(".karte h3").add("font-size", "23px")
        .add("margin", "0 0 4px")
        .add("letter-spacing", "-.02em"))

    # .karte .sub
    ss.add_root_rule(Rule(".karte .sub").add("color", "var(--muted)")
        .add("margin", "0 0 18px")
        .add("font-size", "14.5px"))

    # .feld
    ss.add_root_rule(Rule(".feld").add("border-top", "1px solid var(--line)")
        .add("padding", "12px 0 0")
        .add("margin", "0 0 12px"))

    # .feld dt
    ss.add_root_rule(Rule(".feld dt").add("font-size", "11px")
        .add("font-weight", "700")
        .add("letter-spacing", ".08em")
        .add("text-transform", "uppercase")
        .add("color", "var(--muted)")
        .add("margin", "0 0 3px"))

    # .feld dd
    ss.add_root_rule(Rule(".feld dd").add("margin", "0")
        .add("font-weight", "650"))

    # .blaettern
    ss.add_root_rule(Rule(".blaettern").add("display", "flex")
        .add("gap", "8px")
        .add("margin-top", "16px"))

    # .blaettern button
    ss.add_root_rule(Rule(".blaettern button").add("flex", "1")
        .add("text-align", "center")
        .add("line-height", "1.25")
        .add("padding", "11px 8px"))

    # .legende
    ss.add_root_rule(Rule(".legende").add("display", "flex")
        .add("gap", "22px")
        .add("flex-wrap", "wrap")
        .add("margin", "16px 0 0")
        .add("font-size", "13.5px")
        .add("color", "var(--muted)"))

    # .legende span
    ss.add_root_rule(Rule(".legende span").add("display", "inline-flex")
        .add("align-items", "center")
        .add("gap", "9px"))

    # .strich
    ss.add_root_rule(Rule(".strich").add("width", "30px")
        .add("height", "0")
        .add("border-top-width", "3px")
        .add("border-top-style", "solid")
        .add("display", "inline-block"))

    # .fuss
    ss.add_root_rule(Rule(".fuss").add("margin", "14px 0 0")
        .add("font-size", "13px")
        .add("color", "var(--muted)")
        .add("max-width", "80ch"))

    # .fehler
    ss.add_root_rule(Rule(".fehler").add("padding", "40px")
        .add("text-align", "center")
        .add("color", "var(--muted)"))

    # a
    ss.add_root_rule(Rule("a").add("color", "var(--ac)"))

    # @media (prefers-color-scheme: dark)
    dark = MediaQuery("(prefers-color-scheme: dark)")
    dark_root = Rule(":root")
    dark_root.add("--bg", "#0f1115") \
             .add("--panel", "#171a21") \
             .add("--line", "#262b36") \
             .add("--text", "#f2f4f8") \
             .add("--muted", "#9aa3b2") \
             .add("color-scheme", "dark")
    dark.add_rule(dark_root)
    ss.add_media(dark)

    # @media (max-width: 880px)
    narrow = MediaQuery("(max-width: 880px)")
    narrow.add_rule(Rule(".raster").add("grid-template-columns", "1fr"))
    ss.add_media(narrow)

    return ss


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Erzeugt 3d_b9a6d1.css aus strukturierter Python-Repräsentation."
    )
    parser.add_argument(
        "-o", "--output",
        default="3d_b9a6d1.css",
        help="Zieldatei (Standard: 3d_b9a6d1.css)"
    )
    args = parser.parse_args(argv)

    css = build_stylesheet().to_css()
    header = (
        "/* abstraction-provenance: {\"artifact_sha256\": "
        "\"44e2d260cc90870f3783fdd002b8a4ced896aaee3cc52fb4795053270dbe842a\", "
        "\"source_sha256\": \"b9a6d1d4d9783116bef70521da8501c55e460dc5bd8fb1efea805da22633ddc3\", "
        "\"target_language\": \"css\"} */\n"
        "/* 3d.html — portiert nach css */\n"
        "/* Quelle: html, Projects@clawhub:public/3d.html */\n"
        "/* Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py */\n\n"
    )
    try:
        with open(args.output, "w", encoding="utf-8") as f:
            f.write(header + css + "\n")
    except OSError as e:
        print(f"Fehler beim Schreiben: {e}", file=sys.stderr)
        return 1
    print(f"CSS geschrieben nach {args.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
