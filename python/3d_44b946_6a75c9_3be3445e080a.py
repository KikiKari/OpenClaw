#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "6f25347c518b71e6abac0589836335bdf7c219e3a577d1d250a4d03b1525066a", "source_sha256": "6a75c99c60db4154a2a0f765da8126d4f34bba61eb74e6beb379994d505544fd", "target_language": "python"}
# 3d_44b946.css — portiert nach python
# Quelle: css, Projects@abstractions:css/3d_44b946.css
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
"""
Generiert die CSS-Datei 3d_44b946.css strukturiert aus Python-Datenstrukturen.
"""

import argparse
import sys
from dataclasses import dataclass, field
from typing import Dict, List, Optional, Union


@dataclass
class Declaration:
    property: str
    value: str

    def __str__(self) -> str:
        return f"{self.property}:{self.value}"


@dataclass
class Rule:
    selector: str
    declarations: List[Declaration] = field(default_factory=list)

    def add(self, prop: str, value: str) -> "Rule":
        self.declarations.append(Declaration(prop, value))
        return self

    def __str__(self) -> str:
        if not self.declarations:
            return ""
        decls = ";".join(str(d) for d in self.declarations)
        return f"{self.selector}{{{decls}}}"


@dataclass
class MediaQuery:
    condition: str
    rules: List[Rule] = field(default_factory=list)

    def add_rule(self, selector: str) -> Rule:
        rule = Rule(selector)
        self.rules.append(rule)
        return rule

    def __str__(self) -> str:
        if not self.rules:
            return ""
        inner = "\n".join(str(r) for r in self.rules)
        return f"@media {self.condition}{{{inner}}}"


@dataclass
class Stylesheet:
    rules: List[Rule] = field(default_factory=list)
    media_queries: List[MediaQuery] = field(default_factory=list)

    def add_rule(self, selector: str) -> Rule:
        rule = Rule(selector)
        self.rules.append(rule)
        return rule

    def add_media(self, condition: str) -> MediaQuery:
        mq = MediaQuery(condition)
        self.media_queries.append(mq)
        return mq

    def to_css(self) -> str:
        parts: List[str] = []
        for rule in self.rules:
            s = str(rule)
            if s:
                parts.append(s)
        for mq in self.media_queries:
            s = str(mq)
            if s:
                parts.append(s)
        return "\n".join(parts)


def build_stylesheet() -> Stylesheet:
    ss = Stylesheet()

    # :root — light theme
    root = ss.add_rule(":root")
    root.add("bg", "#fbfaf7") \
        .add("panel", "#fff") \
        .add("line", "#e6e3dc") \
        .add("text", "#16191d") \
        .add("muted", "#5f6773") \
        .add("ac", "#0f766e") \
        .add("buehne", "#0e1420") \
        .add("buehne-line", "#1d2739") \
        .add("color-scheme", "light")

    # @media (prefers-color-scheme: dark)
    mq_dark = ss.add_media("(prefers-color-scheme: dark)")
    dark_root = mq_dark.add_rule(":root")
    dark_root.add("bg", "#0f1115") \
             .add("panel", "#171a21") \
             .add("line", "#262b36") \
             .add("text", "#f2f4f8") \
             .add("muted", "#9aa3b2") \
             .add("color-scheme", "dark")

    # * { box-sizing: border-box }
    ss.add_rule("*").add("box-sizing", "border-box")

    # body
    body = ss.add_rule("body")
    body.add("margin", "0") \
        .add("background", "var(--bg)") \
        .add("color", "var(--text)") \
        .add("font", '15px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif')

    # .wrap
    ss.add_rule(".wrap").add("max-width", "1240px") \
                        .add("margin", "0 auto") \
                        .add("padding", "34px 22px 60px")

    # .technik
    ss.add_rule(".technik").add("font-size", "12px") \
                           .add("font-weight", "700") \
                           .add("letter-spacing", ".1em") \
                           .add("text-transform", "uppercase") \
                           .add("color", "var(--ac)") \
                           .add("margin", "0 0 10px")

    # h1
    ss.add_rule("h1").add("font-size", "clamp(30px,5vw,52px)") \
                     .add("line-height", "1.05") \
                     .add("margin", "0 0 14px") \
                     .add("letter-spacing", "-.03em")

    # .lede
    ss.add_rule(".lede").add("font-size", "16.5px") \
                        .add("color", "var(--muted)") \
                        .add("max-width", "62ch") \
                        .add("margin", "0 0 26px")

    # .raster
    raster = ss.add_rule(".raster")
    raster.add("display", "grid") \
          .add("grid-template-columns", "minmax(0,1fr) 288px") \
          .add("gap", "18px") \
          .add("align-items", "start")

    # @media (max-width: 880px)
    mq_narrow = ss.add_media("(max-width:880px)")
    mq_narrow.add_rule(".raster").add("grid-template-columns", "1fr")

    # .buehne
    buehne = ss.add_rule(".buehne")
    buehne.add("position", "relative") \
          .add("background", "var(--buehne)") \
          .add("border-radius", "14px") \
          .add("overflow", "hidden") \
          .add("min-height", "520px") \
          .add("aspect-ratio", "16/11")

    # .buehne canvas
    ss.add_rule(".buehne canvas").add("display", "block") \
                                 .add("width", "100%") \
                                 .add("height", "100%")

    # .knoepfe
    knoepfe = ss.add_rule(".knoepfe")
    knoepfe.add("position", "absolute") \
           .add("top", "14px") \
           .add("right", "14px") \
           .add("display", "flex") \
           .add("gap", "8px") \
           .add("z-index", "2")

    # button
    btn = ss.add_rule("button")
    btn.add("font", "inherit") \
       .add("font-size", "14px") \
       .add("font-weight", "650") \
       .add("padding", "9px 14px") \
       .add("border-radius", "9px") \
       .add("border", "1px solid var(--line)") \
       .add("background", "var(--panel)") \
       .add("color", "var(--text)") \
       .add("cursor", "pointer")

    # button:hover
    ss.add_rule("button:hover").add("border-color", "var(--ac)")

    # button[aria-pressed="true"]
    ss.add_rule('button[aria-pressed="true"]').add("background", "var(--ac)") \
                                              .add("border-color", "var(--ac)") \
                                              .add("color", "#fff")

    # .karte
    karte = ss.add_rule(".karte")
    karte.add("background", "var(--panel)") \
         .add("border", "1px solid var(--line)") \
         .add("border-radius", "14px") \
         .add("padding", "20px")

    # .karte h2
    ss.add_rule(".karte h2").add("font-size", "11px") \
                            .add("font-weight", "700") \
                            .add("letter-spacing", ".09em") \
                            .add("text-transform", "uppercase") \
                            .add("color", "var(--muted)") \
                            .add("margin", "0 0 12px")

    # .karte h3
    ss.add_rule(".karte h3").add("font-size", "23px") \
                            .add("margin", "0 0 4px") \
                            .add("letter-spacing", "-.02em")

    # .karte .sub
    ss.add_rule(".karte .sub").add("color", "var(--muted)") \
                              .add("margin", "0 0 18px") \
                              .add("font-size", "14.5px")

    # .feld
    feld = ss.add_rule(".feld")
    feld.add("border-top", "1px solid var(--line)") \
        .add("padding", "12px 0 0") \
        .add("margin", "0 0 12px")

    # .feld dt
    ss.add_rule(".feld dt").add("font-size", "11px") \
                           .add("font-weight", "700") \
                           .add("letter-spacing", ".08em") \
                           .add("text-transform", "uppercase") \
                           .add("color", "var(--muted)") \
                           .add("margin", "0 0 3px")

    # .feld dd
    ss.add_rule(".feld dd").add("margin", "0") \
                           .add("font-weight", "650")

    # .blaettern
    ss.add_rule(".blaettern").add("display", "flex") \
                             .add("gap", "8px") \
                             .add("margin-top", "16px")

    # .blaettern button
    ss.add_rule(".blaettern button").add("flex", "1") \
                                    .add("text-align", "center") \
                                    .add("line-height", "1.25") \
                                    .add("padding", "11px 8px")

    # .legende
    legende = ss.add_rule(".legende")
    legende.add("display", "flex") \
           .add("gap", "22px") \
           .add("flex-wrap", "wrap") \
           .add("margin", "16px 0 0") \
           .add("font-size", "13.5px") \
           .add("color", "var(--muted)")

    # .legende span
    ss.add_rule(".legende span").add("display", "inline-flex") \
                                .add("align-items", "center") \
                                .add("gap", "9px")

    # .strich
    ss.add_rule(".strich").add("width", "30px") \
                          .add("height", "0") \
                          .add("border-top-width", "3px") \
                          .add("border-top-style", "solid") \
                          .add("display", "inline-block")

    # .fuss
    ss.add_rule(".fuss").add("margin", "14px 0 0") \
                        .add("font-size", "13px") \
                        .add("color", "var(--muted)") \
                        .add("max-width", "80ch")

    # .fehler
    ss.add_rule(".fehler").add("padding", "40px") \
                          .add("text-align", "center") \
                          .add("color", "var(--muted)")

    # a
    ss.add_rule("a").add("color", "var(--ac)")

    return ss


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Erzeugt die CSS-Datei 3d_44b946.css aus strukturierter Definition."
    )
    parser.add_argument(
        "output",
        nargs="?",
        default="3d_44b946.css",
        help="Zieldatei (Standard: 3d_44b946.css)",
    )
    args = parser.parse_args()

    stylesheet = build_stylesheet()
    css = stylesheet.to_css()

    # Header-Kommentar wie im Original
    header = (
        "/* abstraction-provenance: {\"artifact_sha256\": \"1f978e8c21c98d37fe72bb3120cfa483a0ba69f101e4593c56df63ddf36cdebf\", "
        "\"source_sha256\": \"44b94693f002cdbf68dac4e3bb32cff2600b7ff9320fbd036ebc07aa0df7f30a\", "
        "\"target_language\": \"css\"} */\n"
        "/* 3d.html — portiert nach css */\n"
        "/* Quelle: html, Projects@Vision-Check:public/3d.html */\n"
        "/* Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py */\n"
    )

    try:
        with open(args.output, "w", encoding="utf-8") as f:
            f.write(header + "\n" + css + "\n")
    except OSError as e:
        print(f"Fehler beim Schreiben von {args.output}: {e}", file=sys.stderr)
        return 1

    return 0


if __name__ == "__main__":
    sys.exit(main())
