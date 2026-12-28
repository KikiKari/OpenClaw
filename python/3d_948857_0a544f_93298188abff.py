#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "98f907d1d941aa07fcc0efcffe1d27db20becdef0b8959b55beb593ffd91e4dc", "source_sha256": "0a544f696fa6adcfd2abc921a34651e3da8c00330caa5cc5c57bf5db23a967c0", "target_language": "python"}
# 3d_948857.css — portiert nach python
# Quelle: css, Projects@abstractions:css/3d_948857.css
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

"""Generate the 3d_948857.css stylesheet programmatically."""

from __future__ import annotations
import argparse
import sys
from dataclasses import dataclass, field
from typing import Iterable


@dataclass(slots=True)
class Declaration:
    property: str
    value: str

    def __str__(self) -> str:
        return f"{self.property}:{self.value}"


@dataclass(slots=True)
class Rule:
    selector: str
    declarations: list[Declaration] = field(default_factory=list)

    def add(self, prop: str, value: str) -> Rule:
        self.declarations.append(Declaration(prop, value))
        return self

    def __str__(self) -> str:
        if not self.declarations:
            return ""
        body = ";\n".join(str(d) for d in self.declarations)
        return f"{self.selector}{{{body};}}"


@dataclass(slots=True)
class MediaQuery:
    condition: str
    rules: list[Rule] = field(default_factory=list)

    def add_rule(self, selector: str) -> Rule:
        rule = Rule(selector)
        self.rules.append(rule)
        return rule

    def __str__(self) -> str:
        if not self.rules:
            return ""
        inner = "\n".join(str(r) for r in self.rules)
        return f"@media {self.condition}{{{inner}}}"


@dataclass(slots=True)
class Stylesheet:
    rules: list[Rule] = field(default_factory=list)
    media_queries: list[MediaQuery] = field(default_factory=list)

    def add_rule(self, selector: str) -> Rule:
        rule = Rule(selector)
        self.rules.append(rule)
        return rule

    def add_media(self, condition: str) -> MediaQuery:
        mq = MediaQuery(condition)
        self.media_queries.append(mq)
        return mq

    def __str__(self) -> str:
        parts: list[str] = []
        parts.extend(str(r) for r in self.rules)
        parts.extend(str(mq) for mq in self.media_queries)
        return "\n".join(parts)


def build_stylesheet() -> Stylesheet:
    ss = Stylesheet()

    # :root variables (light)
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

    # Dark mode media query
    dark = ss.add_media("(prefers-color-scheme: dark)")
    dark_root = dark.add_rule(":root")
    dark_root.add("--bg", "#0f1115")
    dark_root.add("--panel", "#171a21")
    dark_root.add("--line", "#262b36")
    dark_root.add("--text", "#f2f4f8")
    dark_root.add("--muted", "#9aa3b2")
    dark_root.add("color-scheme", "dark")

    # Universal box-sizing
    ss.add_rule("*").add("box-sizing", "border-box")

    # body
    body = ss.add_rule("body")
    body.add("margin", "0")
    body.add("background", "var(--bg)")
    body.add("color", "var(--text)")
    body.add("font", '15px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif')

    # .wrap
    ss.add_rule(".wrap").add("max-width", "1240px").add("margin", "0 auto").add("padding", "34px 22px 60px")

    # .technik
    ss.add_rule(".technik").add("font-size", "12px").add("font-weight", "700").add("letter-spacing", ".1em").add("text-transform", "uppercase").add("color", "var(--ac)").add("margin", "0 0 10px")

    # h1
    ss.add_rule("h1").add("font-size", "clamp(30px,5vw,52px)").add("line-height", "1.05").add("margin", "0 0 14px").add("letter-spacing", "-.03em")

    # .lede
    ss.add_rule(".lede").add("font-size", "16.5px").add("color", "var(--muted)").add("max-width", "62ch").add("margin", "0 0 26px")

    # .raster
    raster = ss.add_rule(".raster")
    raster.add("display", "grid")
    raster.add("grid-template-columns", "minmax(0,1fr) 288px")
    raster.add("gap", "18px")
    raster.add("align-items", "start")

    # .raster responsive
    mq_raster = ss.add_media("(max-width:880px)")
    mq_raster.add_rule(".raster").add("grid-template-columns", "1fr")

    # .buehne
    buehne = ss.add_rule(".buehne")
    buehne.add("position", "relative")
    buehne.add("background", "var(--buehne)")
    buehne.add("border-radius", "14px")
    buehne.add("overflow", "hidden")
    buehne.add("min-height", "520px")
    buehne.add("aspect-ratio", "16/11")

    # .buehne canvas
    ss.add_rule(".buehne canvas").add("display", "block").add("width", "100%").add("height", "100%")

    # .knoepfe
    knoepfe = ss.add_rule(".knoepfe")
    knoepfe.add("position", "absolute")
    knoepfe.add("top", "14px")
    knoepfe.add("right", "14px")
    knoepfe.add("display", "flex")
    knoepfe.add("gap", "8px")
    knoepfe.add("z-index", "2")

    # button
    btn = ss.add_rule("button")
    btn.add("font", "inherit")
    btn.add("font-size", "14px")
    btn.add("font-weight", "650")
    btn.add("padding", "9px 14px")
    btn.add("border-radius", "9px")
    btn.add("border", "1px solid var(--line)")
    btn.add("background", "var(--panel)")
    btn.add("color", "var(--text)")
    btn.add("cursor", "pointer")

    # button:hover
    ss.add_rule("button:hover").add("border-color", "var(--ac)")

    # button[aria-pressed="true"]
    ss.add_rule('button[aria-pressed="true"]').add("background", "var(--ac)").add("border-color", "var(--ac)").add("color", "#fff")

    # .karte
    karte = ss.add_rule(".karte")
    karte.add("background", "var(--panel)")
    karte.add("border", "1px solid var(--line)")
    karte.add("border-radius", "14px")
    karte.add("padding", "20px")

    # .karte h2
    ss.add_rule(".karte h2").add("font-size", "11px").add("font-weight", "700").add("letter-spacing", ".09em").add("text-transform", "uppercase").add("color", "var(--muted)").add("margin", "0 0 12px")

    # .karte h3
    ss.add_rule(".karte h3").add("font-size", "23px").add("margin", "0 0 4px").add("letter-spacing", "-.02em")

    # .karte .sub
    ss.add_rule(".karte .sub").add("color", "var(--muted)").add("margin", "0 0 18px").add("font-size", "14.5px")

    # .feld
    feld = ss.add_rule(".feld")
    feld.add("border-top", "1px solid var(--line)")
    feld.add("padding", "12px 0 0")
    feld.add("margin", "0 0 12px")

    # .feld dt
    ss.add_rule(".feld dt").add("font-size", "11px").add("font-weight", "700").add("letter-spacing", ".08em").add("text-transform", "uppercase").add("color", "var(--muted)").add("margin", "0 0 3px")

    # .feld dd
    ss.add_rule(".feld dd").add("margin", "0").add("font-weight", "650")

    # .blaettern
    blaettern = ss.add_rule(".blaettern")
    blaettern.add("display", "flex")
    blaettern.add("gap", "8px")
    blaettern.add("margin-top", "16px")

    # .blaettern button
    ss.add_rule(".blaettern button").add("flex", "1").add("text-align", "center").add("line-height", "1.25").add("padding", "11px 8px")

    # .legende
    legende = ss.add_rule(".legende")
    legende.add("display", "flex")
    legende.add("gap", "22px")
    legende.add("flex-wrap", "wrap")
    legende.add("margin", "16px 0 0")
    legende.add("font-size", "13.5px")
    legende.add("color", "var(--muted)")

    # .legende span
    ss.add_rule(".legende span").add("display", "inline-flex").add("align-items", "center").add("gap", "9px")

    # .strich
    strich = ss.add_rule(".strich")
    strich.add("width", "30px")
    strich.add("height", "0")
    strich.add("border-top-width", "3px")
    strich.add("border-top-style", "solid")
    strich.add("display", "inline-block")

    # .fuss
    ss.add_rule(".fuss").add("margin", "14px 0 0").add("font-size", "13px").add("color", "var(--muted)").add("max-width", "80ch")

    # .fehler
    ss.add_rule(".fehler").add("padding", "40px").add("text-align", "center").add("color", "var(--muted)")

    # a
    ss.add_rule("a").add("color", "var(--ac)")

    return ss


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generate 3d_948857.css")
    parser.add_argument("-o", "--output", required=True, help="Output CSS file path")
    args = parser.parse_args(argv)

    stylesheet = build_stylesheet()
    css_text = str(stylesheet)

    with open(args.output, "w", encoding="utf-8") as f:
        f.write(css_text)

    return 0


if __name__ == "__main__":
    sys.exit(main())
