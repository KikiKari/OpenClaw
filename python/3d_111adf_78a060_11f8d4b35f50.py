#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "fb5d88c9701058d79b1a831c6e4789c907a3b3f3d84cceec51b10c1646eafa3e", "source_sha256": "78a0609ef754dbf7d5febd3f84528c99312484c2849efc2a8b8f79ee4a5792e3", "target_language": "python"}
# 3d_111adf.css — portiert nach python
# Quelle: css, Projects@abstractions:css/3d_111adf.css
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
"""
Generiert die CSS-Datei 3d_111adf.css strukturiert.
"""

from __future__ import annotations
import argparse
import sys
from dataclasses import dataclass, field
from typing import Any


@dataclass
class Rule:
    selector: str
    properties: dict[str, str] = field(default_factory=dict)
    children: list["Rule"] = field(default_factory=list)

    def add_prop(self, name: str, value: str) -> "Rule":
        self.properties[name] = value
        return self

    def add_child(self, child: "Rule") -> "Rule":
        self.children.append(child)
        return self


@dataclass
class MediaQuery:
    condition: str
    rules: list[Rule] = field(default_factory=list)

    def add_rule(self, rule: Rule) -> "MediaQuery":
        self.rules.append(rule)
        return self


class CSSBuilder:
    def __init__(self) -> None:
        self.rules: list[Rule] = []
        self.media_queries: list[MediaQuery] = []
        self.comments: list[str] = []

    def add_comment(self, text: str) -> "CSSBuilder":
        self.comments.append(text)
        return self

    def rule(self, selector: str) -> Rule:
        r = Rule(selector=selector)
        self.rules.append(r)
        return r

    def media(self, condition: str) -> MediaQuery:
        mq = MediaQuery(condition=condition)
        self.media_queries.append(mq)
        return mq

    def _format_props(self, props: dict[str, str], indent: str) -> str:
        if not props:
            return ""
        lines = [f"{indent}{k}:{v};" for k, v in props.items()]
        return "\n".join(lines)

    def _render_rule(self, rule: Rule, depth: int = 0) -> str:
        indent = "  " * depth
        inner_indent = "  " * (depth + 1)
        parts = [f"{indent}{rule.selector} {{"]
        if rule.properties:
            parts.append(self._format_props(rule.properties, inner_indent))
        for child in rule.children:
            parts.append(self._render_rule(child, depth + 1))
        parts.append(f"{indent}}}")
        return "\n".join(parts)

    def _render_media(self, mq: MediaQuery) -> str:
        lines = [f"@media {mq.condition} {{"]
        for rule in mq.rules:
            lines.append(self._render_rule(rule, 1))
        lines.append("}")
        return "\n".join(lines)

    def build(self) -> str:
        out: list[str] = []
        if self.comments:
            out.extend(f"/* {c} */" for c in self.comments)
            out.append("")
        for rule in self.rules:
            out.append(self._render_rule(rule))
        for mq in self.media_queries:
            out.append(self._render_media(mq))
        return "\n".join(out) + "\n"


def build_css() -> CSSBuilder:
    css = CSSBuilder()

    css.add_comment("abstraction-provenance: {\"artifact_sha256\": \"2f3de4b836bb7acbce554cafb1872078b7cb29aafb1f6de9aa7764a02f9a2cdd\", \"source_sha256\": \"111adf6b9c65ce31302bda7f1c9a87ea50cbd03c92f40bbe5efb205927786223\", \"target_language\": \"css\"}")
    css.add_comment("3d.html — portiert nach css")
    css.add_comment("Quelle: html, Projects@Weather-Check:public/3d.html")
    css.add_comment("Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py")

    # :root light
    css.rule(":root").add_prop("--bg", "#fbfaf7").add_prop("--panel", "#fff").add_prop("--line", "#e6e3dc").add_prop("--text", "#16191d").add_prop("--muted", "#5f6773").add_prop("--ac", "#2481cc").add_prop("--buehne", "#0e1420").add_prop("--buehne-line", "#1d2739").add_prop("color-scheme", "light")

    # dark mode media query
    mq_dark = css.media("(prefers-color-scheme: dark)")
    mq_dark.add_rule(
        css.rule(":root").add_prop("--bg", "#0f1115").add_prop("--panel", "#171a21").add_prop("--line", "#262b36").add_prop("--text", "#f2f4f8").add_prop("--muted", "#9aa3b2").add_prop("color-scheme", "dark")
    )

    # * universal
    css.rule("*").add_prop("box-sizing", "border-box")

    # body
    css.rule("body").add_prop("margin", "0").add_prop("background", "var(--bg)").add_prop("color", "var(--text)").add_prop("font", "15px/1.55 -apple-system,BlinkMacSystemFont,\"Segoe UI\",Roboto,sans-serif")

    # .wrap
    css.rule(".wrap").add_prop("max-width", "1240px").add_prop("margin", "0 auto").add_prop("padding", "34px 22px 60px")

    # .technik
    css.rule(".technik").add_prop("font-size", "12px").add_prop("font-weight", "700").add_prop("letter-spacing", ".1em").add_prop("text-transform", "uppercase").add_prop("color", "var(--ac)").add_prop("margin", "0 0 10px")

    # h1
    css.rule("h1").add_prop("font-size", "clamp(30px,5vw,52px)").add_prop("line-height", "1.05").add_prop("margin", "0 0 14px").add_prop("letter-spacing", "-.03em")

    # .lede
    css.rule(".lede").add_prop("font-size", "16.5px").add_prop("color", "var(--muted)").add_prop("max-width", "62ch").add_prop("margin", "0 0 26px")

    # .raster
    css.rule(".raster").add_prop("display", "grid").add_prop("grid-template-columns", "minmax(0,1fr) 288px").add_prop("gap", "18px").add_prop("align-items", "start")

    # .raster media query
    mq_raster = css.media("(max-width:880px)")
    mq_raster.add_rule(css.rule(".raster").add_prop("grid-template-columns", "1fr"))

    # .buehne
    css.rule(".buehne").add_prop("position", "relative").add_prop("background", "var(--buehne)").add_prop("border-radius", "14px").add_prop("overflow", "hidden").add_prop("min-height", "520px").add_prop("aspect-ratio", "16/11")

    # .buehne canvas
    css.rule(".buehne canvas").add_prop("display", "block").add_prop("width", "100%").add_prop("height", "100%")

    # .knoepfe
    css.rule(".knoepfe").add_prop("position", "absolute").add_prop("top", "14px").add_prop("right", "14px").add_prop("display", "flex").add_prop("gap", "8px").add_prop("z-index", "2")

    # button
    css.rule("button").add_prop("font", "inherit").add_prop("font-size", "14px").add_prop("font-weight", "650").add_prop("padding", "9px 14px").add_prop("border-radius", "9px").add_prop("border", "1px solid var(--line)").add_prop("background", "var(--panel)").add_prop("color", "var(--text)").add_prop("cursor", "pointer")

    # button:hover
    css.rule("button:hover").add_prop("border-color", "var(--ac)")

    # button[aria-pressed="true"]
    css.rule('button[aria-pressed="true"]').add_prop("background", "var(--ac)").add_prop("border-color", "var(--ac)").add_prop("color", "#fff")

    # .karte
    css.rule(".karte").add_prop("background", "var(--panel)").add_prop("border", "1px solid var(--line)").add_prop("border-radius", "14px").add_prop("padding", "20px")

    # .karte h2
    css.rule(".karte h2").add_prop("font-size", "11px").add_prop("font-weight", "700").add_prop("letter-spacing", ".09em").add_prop("text-transform", "uppercase").add_prop("color", "var(--muted)").add_prop("margin", "0 0 12px")

    # .karte h3
    css.rule(".karte h3").add_prop("font-size", "23px").add_prop("margin", "0 0 4px").add_prop("letter-spacing", "-.02em")

    # .karte .sub
    css.rule(".karte .sub").add_prop("color", "var(--muted)").add_prop("margin", "0 0 18px").add_prop("font-size", "14.5px")

    # .feld
    css.rule(".feld").add_prop("border-top", "1px solid var(--line)").add_prop("padding", "12px 0 0").add_prop("margin", "0 0 12px")

    # .feld dt
    css.rule(".feld dt").add_prop("font-size", "11px").add_prop("font-weight", "700").add_prop("letter-spacing", ".08em").add_prop("text-transform", "uppercase").add_prop("color", "var(--muted)").add_prop("margin", "0 0 3px")

    # .feld dd
    css.rule(".feld dd").add_prop("margin", "0").add_prop("font-weight", "650")

    # .blaettern
    css.rule(".blaettern").add_prop("display", "flex").add_prop("gap", "8px").add_prop("margin-top", "16px")

    # .blaettern button
    css.rule(".blaettern button").add_prop("flex", "1").add_prop("text-align", "center").add_prop("line-height", "1.25").add_prop("padding", "11px 8px")

    # .legende
    css.rule(".legende").add_prop("display", "flex").add_prop("gap", "22px").add_prop("flex-wrap", "wrap").add_prop("margin", "16px 0 0").add_prop("font-size", "13.5px").add_prop("color", "var(--muted)")

    # .legende span
    css.rule(".legende span").add_prop("display", "inline-flex").add_prop("align-items", "center").add_prop("gap", "9px")

    # .strich
    css.rule(".strich").add_prop("width", "30px").add_prop("height", "0").add_prop("border-top-width", "3px").add_prop("border-top-style", "solid").add_prop("display", "inline-block")

    # .fuss
    css.rule(".fuss").add_prop("margin", "14px 0 0").add_prop("font-size", "13px").add_prop("color", "var(--muted)").add_prop("max-width", "80ch")

    # .fehler
    css.rule(".fehler").add_prop("padding", "40px").add_prop("text-align", "center").add_prop("color", "var(--muted)")

    # a
    css.rule("a").add_prop("color", "var(--ac)")

    return css


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generiere 3d_111adf.css")
    parser.add_argument("-o", "--output", required=True, help="Zieldatei für das generierte CSS")
    args = parser.parse_args(argv)

    css = build_css()
    content = css.build()

    try:
        with open(args.output, "w", encoding="utf-8") as f:
            f.write(content)
    except OSError as e:
        print(f"Fehler beim Schreiben: {e}", file=sys.stderr)
        return 1

    return 0


if __name__ == "__main__":
    sys.exit(main())
