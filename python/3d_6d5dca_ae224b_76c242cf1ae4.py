#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "55669017a328bf645d45f0ed8bb87addce2a58289ffc07858b92353d2747d7d0", "source_sha256": "ae224b864df513a46a769f0fe19abfb7c73476d216d27f3ee58eb775c3ea7e22", "target_language": "python"}
# 3d_6d5dca.css — portiert nach python
# Quelle: css, Projects@abstractions:css/3d_6d5dca.css
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
"""
Generiert die CSS-Datei 3d_6d5dca.css strukturiert aus Python-Datenstrukturen.
"""

import argparse
import sys
from dataclasses import dataclass, field
from typing import Dict, List, Optional, Union


@dataclass
class Declaration:
    property: str
    value: str
    important: bool = False

    def __str__(self) -> str:
        imp = " !important" if self.important else ""
        return f"{self.property}:{self.value}{imp};"


@dataclass
class Rule:
    selector: str
    declarations: List[Declaration] = field(default_factory=list)

    def add(self, prop: str, value: str, important: bool = False) -> "Rule":
        self.declarations.append(Declaration(prop, value, important))
        return self

    def __str__(self) -> str:
        if not self.declarations:
            return ""
        decls = "\n".join(f"  {d}" for d in self.declarations)
        return f"{self.selector}{{\n{decls}\n}}"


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
        rules_str = "\n".join(str(r) for r in self.rules)
        return f"@media {self.condition}{{\n{rules_str}\n}}"


@dataclass
class Stylesheet:
    rules: List[Rule] = field(default_factory=list)
    media_queries: List[MediaQuery] = field(default_factory=list)
    comments: List[str] = field(default_factory=list)

    def add_rule(self, selector: str) -> Rule:
        rule = Rule(selector)
        self.rules.append(rule)
        return rule

    def add_media(self, condition: str) -> MediaQuery:
        mq = MediaQuery(condition)
        self.media_queries.append(mq)
        return mq

    def add_comment(self, text: str) -> None:
        self.comments.append(text)

    def __str__(self) -> str:
        parts = []
        if self.comments:
            parts.append("\n".join(f"/* {c} */" for c in self.comments))
        parts.extend(str(r) for r in self.rules if r.declarations)
        parts.extend(str(mq) for mq in self.media_queries if mq.rules)
        return "\n\n".join(parts)


def build_stylesheet() -> Stylesheet:
    ss = Stylesheet()

    ss.add_comment("abstraction-provenance: {\"artifact_sha256\": \"da39a715d79c9ef8e8bf88d895ad853db980151af716e068801201b4da801614\", \"source_sha256\": \"6d5dca1c8e19dae2ce42eb7176af64667ccb1401e8cd9c26f7687d201f7eeca8\", \"target_language\": \"css\"}")
    ss.add_comment("3d.html — portiert nach css")
    ss.add_comment("Quelle: html, Projects@TikTok-Live-Companion:public/3d.html")
    ss.add_comment("auch in: Projects@TikTok-Live-Companion-Android:public/3d.html")
    ss.add_comment("auch in: Projects@TikTok-Live-Companion-iOS:public/3d.html")
    ss.add_comment("auch in: Projects@vercel/install-and-configure-vercel-s-8vf8rt:public/3d.html")
    ss.add_comment("auch in: 1 weiteren Fundstellen")
    ss.add_comment("Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py")

    # :root
    root = ss.add_rule(":root")
    root.add("--bg", "#fbfaf7")
    root.add("--panel", "#fff")
    root.add("--line", "#e6e3dc")
    root.add("--text", "#16191d")
    root.add("--muted", "#5f6773")
    root.add("--ac", "#fe2c55")
    root.add("--buehne", "#0e1420")
    root.add("--buehne-line", "#1d2739")
    root.add("color-scheme", "light")

    # @media (prefers-color-scheme: dark)
    dark = ss.add_media("(prefers-color-scheme: dark)")
    dark_root = dark.add_rule(":root")
    dark_root.add("--bg", "#0f1115")
    dark_root.add("--panel", "#171a21")
    dark_root.add("--line", "#262b36")
    dark_root.add("--text", "#f2f4f8")
    dark_root.add("--muted", "#9aa3b2")
    dark_root.add("color-scheme", "dark")

    # *
    star = ss.add_rule("*")
    star.add("box-sizing", "border-box")

    # body
    body = ss.add_rule("body")
    body.add("margin", "0")
    body.add("background", "var(--bg)")
    body.add("color", "var(--text)")
    body.add("font", '15px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif')

    # .wrap
    wrap = ss.add_rule(".wrap")
    wrap.add("max-width", "1240px")
    wrap.add("margin", "0 auto")
    wrap.add("padding", "34px 22px 60px")

    # .technik
    technik = ss.add_rule(".technik")
    technik.add("font-size", "12px")
    technik.add("font-weight", "700")
    technik.add("letter-spacing", ".1em")
    technik.add("text-transform", "uppercase")
    technik.add("color", "var(--ac)")
    technik.add("margin", "0 0 10px")

    # h1
    h1 = ss.add_rule("h1")
    h1.add("font-size", "clamp(30px,5vw,52px)")
    h1.add("line-height", "1.05")
    h1.add("margin", "0 0 14px")
    h1.add("letter-spacing", "-.03em")

    # .lede
    lede = ss.add_rule(".lede")
    lede.add("font-size", "16.5px")
    lede.add("color", "var(--muted)")
    lede.add("max-width", "62ch")
    lede.add("margin", "0 0 26px")

    # .raster
    raster = ss.add_rule(".raster")
    raster.add("display", "grid")
    raster.add("grid-template-columns", "minmax(0,1fr) 288px")
    raster.add("gap", "18px")
    raster.add("align-items", "start")

    # @media (max-width: 880px)
    mq880 = ss.add_media("(max-width: 880px)")
    mq880_raster = mq880.add_rule(".raster")
    mq880_raster.add("grid-template-columns", "1fr")

    # .buehne
    buehne = ss.add_rule(".buehne")
    buehne.add("position", "relative")
    buehne.add("background", "var(--buehne)")
    buehne.add("border-radius", "14px")
    buehne.add("overflow", "hidden")
    buehne.add("min-height", "520px")
    buehne.add("aspect-ratio", "16/11")

    # .buehne canvas
    buehne_canvas = ss.add_rule(".buehne canvas")
    buehne_canvas.add("display", "block")
    buehne_canvas.add("width", "100%")
    buehne_canvas.add("height", "100%")

    # .knoepfe
    knoepfe = ss.add_rule(".knoepfe")
    knoepfe.add("position", "absolute")
    knoepfe.add("top", "14px")
    knoepfe.add("right", "14px")
    knoepfe.add("display", "flex")
    knoepfe.add("gap", "8px")
    knoepfe.add("z-index", "2")

    # button
    button = ss.add_rule("button")
    button.add("font", "inherit")
    button.add("font-size", "14px")
    button.add("font-weight", "650")
    button.add("padding", "9px 14px")
    button.add("border-radius", "9px")
    button.add("border", "1px solid var(--line)")
    button.add("background", "var(--panel)")
    button.add("color", "var(--text)")
    button.add("cursor", "pointer")

    # button:hover
    button_hover = ss.add_rule("button:hover")
    button_hover.add("border-color", "var(--ac)")

    # button[aria-pressed="true"]
    button_pressed = ss.add_rule('button[aria-pressed="true"]')
    button_pressed.add("background", "var(--ac)")
    button_pressed.add("border-color", "var(--ac)")
    button_pressed.add("color", "#fff")

    # .karte
    karte = ss.add_rule(".karte")
    karte.add("background", "var(--panel)")
    karte.add("border", "1px solid var(--line)")
    karte.add("border-radius", "14px")
    karte.add("padding", "20px")

    # .karte h2
    karte_h2 = ss.add_rule(".karte h2")
    karte_h2.add("font-size", "11px")
    karte_h2.add("font-weight", "700")
    karte_h2.add("letter-spacing", ".09em")
    karte_h2.add("text-transform", "uppercase")
    karte_h2.add("color", "var(--muted)")
    karte_h2.add("margin", "0 0 12px")

    # .karte h3
    karte_h3 = ss.add_rule(".karte h3")
    karte_h3.add("font-size", "23px")
    karte_h3.add("margin", "0 0 4px")
    karte_h3.add("letter-spacing", "-.02em")

    # .karte .sub
    karte_sub = ss.add_rule(".karte .sub")
    karte_sub.add("color", "var(--muted)")
    karte_sub.add("margin", "0 0 18px")
    karte_sub.add("font-size", "14.5px")

    # .feld
    feld = ss.add_rule(".feld")
    feld.add("border-top", "1px solid var(--line)")
    feld.add("padding", "12px 0 0")
    feld.add("margin", "0 0 12px")

    # .feld dt
    feld_dt = ss.add_rule(".feld dt")
    feld_dt.add("font-size", "11px")
    feld_dt.add("font-weight", "700")
    feld_dt.add("letter-spacing", ".08em")
    feld_dt.add("text-transform", "uppercase")
    feld_dt.add("color", "var(--muted)")
    feld_dt.add("margin", "0 0 3px")

    # .feld dd
    feld_dd = ss.add_rule(".feld dd")
    feld_dd.add("margin", "0")
    feld_dd.add("font-weight", "650")

    # .blaettern
    blaettern = ss.add_rule(".blaettern")
    blaettern.add("display", "flex")
    blaettern.add("gap", "8px")
    blaettern.add("margin-top", "16px")

    # .blaettern button
    blaettern_btn = ss.add_rule(".blaettern button")
    blaettern_btn.add("flex", "1")
    blaettern_btn.add("text-align", "center")
    blaettern_btn.add("line-height", "1.25")
    blaettern_btn.add("padding", "11px 8px")

    # .legende
    legende = ss.add_rule(".legende")
    legende.add("display", "flex")
    legende.add("gap", "22px")
    legende.add("flex-wrap", "wrap")
    legende.add("margin", "16px 0 0")
    legende.add("font-size", "13.5px")
    legende.add("color", "var(--muted)")

    # .legende span
    legende_span = ss.add_rule(".legende span")
    legende_span.add("display", "inline-flex")
    legende_span.add("align-items", "center")
    legende_span.add("gap", "9px")

    # .strich
    strich = ss.add_rule(".strich")
    strich.add("width", "30px")
    strich.add("height", "0")
    strich.add("border-top-width", "3px")
    strich.add("border-top-style", "solid")
    strich.add("display", "inline-block")

    # .fuss
    fuss = ss.add_rule(".fuss")
    fuss.add("margin", "14px 0 0")
    fuss.add("font-size", "13px")
    fuss.add("color", "var(--muted)")
    fuss.add("max-width", "80ch")

    # .fehler
    fehler = ss.add_rule(".fehler")
    fehler.add("padding", "40px")
    fehler.add("text-align", "center")
    fehler.add("color", "var(--muted)")

    # a
    a = ss.add_rule("a")
    a.add("color", "var(--ac)")

    return ss


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Erzeugt die CSS-Datei 3d_6d5dca.css"
    )
    parser.add_argument(
        "-o", "--output",
        default="3d_6d5dca.css",
        help="Zieldatei (Standard: 3d_6d5dca.css)"
    )
    args = parser.parse_args()

    stylesheet = build_stylesheet()
    css_output = str(stylesheet)

    try:
        with open(args.output, "w", encoding="utf-8") as f:
            f.write(css_output)
        print(f"CSS geschrieben nach {args.output}", file=sys.stderr)
        return 0
    except OSError as e:
        print(f"Fehler beim Schreiben: {e}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
