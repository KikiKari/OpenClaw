#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "a0652b6bb194fd39eeb358f74887058f8c2334efa2dd28f87bd6a29f4b836d16", "source_sha256": "e3cd6eda561d58e7961cd79f7fcbc220a22dcc852ec0d5e7b4413963a5479e04", "target_language": "python"}
# 3d_8fe323.css — portiert nach python
# Quelle: css, Projects@abstractions:css/3d_8fe323.css
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
"""
Generiert die CSS-Datei 3d_8fe323.css strukturiert aus Python-Datenstrukturen.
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
    children: list[Rule] = field(default_factory=list)

    def add_prop(self, name: str, value: str) -> Rule:
        self.properties[name] = value
        return self

    def add_child(self, rule: Rule) -> Rule:
        self.children.append(rule)
        return self


@dataclass
class MediaQuery:
    condition: str
    rules: list[Rule] = field(default_factory=list)

    def add_rule(self, rule: Rule) -> MediaQuery:
        self.rules.append(rule)
        return self


class CSSBuilder:
    def __init__(self) -> None:
        self._rules: list[Rule] = []
        self._media_queries: list[MediaQuery] = []
        self._header_comments: list[str] = []

    def add_comment(self, comment: str) -> CSSBuilder:
        self._header_comments.append(comment)
        return self

    def add_rule(self, selector: str, **props: str) -> Rule:
        rule = Rule(selector=selector, properties=props)
        self._rules.append(rule)
        return rule

    def add_media(self, condition: str) -> MediaQuery:
        mq = MediaQuery(condition=condition)
        self._media_queries.append(mq)
        return mq

    def _format_props(self, props: dict[str, str], indent: str) -> str:
        if not props:
            return ""
        lines = [f"{indent}{k}:{v}" for k, v in props.items()]
        return "\n".join(lines) + ";"

    def _render_rule(self, rule: Rule, indent: str = "") -> str:
        parts = [f"{indent}{rule.selector} {{"]
        inner_indent = indent + "  "
        if rule.properties:
            parts.append(self._format_props(rule.properties, inner_indent))
        for child in rule.children:
            parts.append(self._render_rule(child, inner_indent))
        parts.append(f"{indent}}}")
        return "\n".join(parts)

    def _render_media(self, mq: MediaQuery, indent: str = "") -> str:
        parts = [f"{indent}@media {mq.condition} {{"]
        inner_indent = indent + "  "
        for rule in mq.rules:
            parts.append(self._render_rule(rule, inner_indent))
        parts.append(f"{indent}}}")
        return "\n".join(parts)

    def build(self) -> str:
        out: list[str] = []
        for c in self._header_comments:
            out.append(f"/* {c} */")
        out.append("")
        for rule in self._rules:
            out.append(self._render_rule(rule))
        for mq in self._media_queries:
            out.append("")
            out.append(self._render_media(mq))
        return "\n".join(out) + "\n"


def build_css() -> CSSBuilder:
    css = CSSBuilder()

    css.add_comment("abstraction-provenance: {\"artifact_sha256\": \"e5485134ed23cf810a872bf8da533311c9bd907335b7f5e25e27898388884dee\", \"source_sha256\": \"8fe32382ab5ff91202670a922795bed4cbcee9f4b6da871c5fc4f3514f1ae097\", \"target_language\": \"css\"}")
    css.add_comment("3d.html — portiert nach css")
    css.add_comment("Quelle: html, Projects@abstractions:public/3d.html")
    css.add_comment("Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py")

    # :root
    css.add_rule(
        ":root",
        **{
            "--bg": "#fbfaf7",
            "--panel": "#fff",
            "--line": "#e6e3dc",
            "--text": "#16191d",
            "--muted": "#5f6773",
            "--ac": "#0f766e",
            "--buehne": "#0e1420",
            "--buehne-line": "#1d2739",
            "color-scheme": "light",
        },
    )

    # Dark mode media query
    dark = css.add_media("(prefers-color-scheme: dark)")
    dark.add_rule(
        ":root",
        **{
            "--bg": "#0f1115",
            "--panel": "#171a21",
            "--line": "#262b36",
            "--text": "#f2f4f8",
            "--muted": "#9aa3b2",
            "color-scheme": "dark",
        },
    )

    # Universal selector
    css.add_rule("*", **{"box-sizing": "border-box"})

    # body
    css.add_rule(
        "body",
        **{
            "margin": "0",
            "background": "var(--bg)",
            "color": "var(--text)",
            "font": '15px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif',
        },
    )

    # .wrap
    css.add_rule(".wrap", **{"max-width": "1240px", "margin": "0 auto", "padding": "34px 22px 60px"})

    # .technik
    css.add_rule(
        ".technik",
        **{
            "font-size": "12px",
            "font-weight": "700",
            "letter-spacing": ".1em",
            "text-transform": "uppercase",
            "color": "var(--ac)",
            "margin": "0 0 10px",
        },
    )

    # h1
    css.add_rule(
        "h1",
        **{
            "font-size": "clamp(30px,5vw,52px)",
            "line-height": "1.05",
            "margin": "0 0 14px",
            "letter-spacing": "-.03em",
        },
    )

    # .lede
    css.add_rule(
        ".lede",
        **{
            "font-size": "16.5px",
            "color": "var(--muted)",
            "max-width": "62ch",
            "margin": "0 0 26px",
        },
    )

    # .raster
    css.add_rule(
        ".raster",
        **{
            "display": "grid",
            "grid-template-columns": "minmax(0,1fr) 288px",
            "gap": "18px",
            "align-items": "start",
        },
    )

    # .raster media query
    mq_raster = css.add_media("(max-width:880px)")
    mq_raster.add_rule(".raster", **{"grid-template-columns": "1fr"})

    # .buehne
    css.add_rule(
        ".buehne",
        **{
            "position": "relative",
            "background": "var(--buehne)",
            "border-radius": "14px",
            "overflow": "hidden",
            "min-height": "520px",
            "aspect-ratio": "16/11",
        },
    )

    # .buehne canvas
    css.add_rule(".buehne canvas", **{"display": "block", "width": "100%", "height": "100%"})

    # .knoepfe
    css.add_rule(
        ".knoepfe",
        **{
            "position": "absolute",
            "top": "14px",
            "right": "14px",
            "display": "flex",
            "gap": "8px",
            "z-index": "2",
        },
    )

    # button
    css.add_rule(
        "button",
        **{
            "font": "inherit",
            "font-size": "14px",
            "font-weight": "650",
            "padding": "9px 14px",
            "border-radius": "9px",
            "border": "1px solid var(--line)",
            "background": "var(--panel)",
            "color": "var(--text)",
            "cursor": "pointer",
        },
    )

    # button:hover
    css.add_rule("button:hover", **{"border-color": "var(--ac)"})

    # button[aria-pressed="true"]
    css.add_rule(
        'button[aria-pressed="true"]',
        **{
            "background": "var(--ac)",
            "border-color": "var(--ac)",
            "color": "#fff",
        },
    )

    # .karte
    css.add_rule(
        ".karte",
        **{
            "background": "var(--panel)",
            "border": "1px solid var(--line)",
            "border-radius": "14px",
            "padding": "20px",
        },
    )

    # .karte h2
    css.add_rule(
        ".karte h2",
        **{
            "font-size": "11px",
            "font-weight": "700",
            "letter-spacing": ".09em",
            "text-transform": "uppercase",
            "color": "var(--muted)",
            "margin": "0 0 12px",
        },
    )

    # .karte h3
    css.add_rule(
        ".karte h3",
        **{
            "font-size": "23px",
            "margin": "0 0 4px",
            "letter-spacing": "-.02em",
        },
    )

    # .karte .sub
    css.add_rule(
        ".karte .sub",
        **{
            "color": "var(--muted)",
            "margin": "0 0 18px",
            "font-size": "14.5px",
        },
    )

    # .feld
    css.add_rule(
        ".feld",
        **{
            "border-top": "1px solid var(--line)",
            "padding": "12px 0 0",
            "margin": "0 0 12px",
        },
    )

    # .feld dt
    css.add_rule(
        ".feld dt",
        **{
            "font-size": "11px",
            "font-weight": "700",
            "letter-spacing": ".08em",
            "text-transform": "uppercase",
            "color": "var(--muted)",
            "margin": "0 0 3px",
        },
    )

    # .feld dd
    css.add_rule(".feld dd", **{"margin": "0", "font-weight": "650"})

    # .blaettern
    css.add_rule(
        ".blaettern",
        **{
            "display": "flex",
            "gap": "8px",
            "margin-top": "16px",
        },
    )

    # .blaettern button
    css.add_rule(
        ".blaettern button",
        **{
            "flex": "1",
            "text-align": "center",
            "line-height": "1.25",
            "padding": "11px 8px",
        },
    )

    # .legende
    css.add_rule(
        ".legende",
        **{
            "display": "flex",
            "gap": "22px",
            "flex-wrap": "wrap",
            "margin": "16px 0 0",
            "font-size": "13.5px",
            "color": "var(--muted)",
        },
    )

    # .legende span
    css.add_rule(
        ".legende span",
        **{
            "display": "inline-flex",
            "align-items": "center",
            "gap": "9px",
        },
    )

    # .strich
    css.add_rule(
        ".strich",
        **{
            "width": "30px",
            "height": "0",
            "border-top-width": "3px",
            "border-top-style": "solid",
            "display": "inline-block",
        },
    )

    # .fuss
    css.add_rule(
        ".fuss",
        **{
            "margin": "14px 0 0",
            "font-size": "13px",
            "color": "var(--muted)",
            "max-width": "80ch",
        },
    )

    # .fehler
    css.add_rule(
        ".fehler",
        **{
            "padding": "40px",
            "text-align": "center",
            "color": "var(--muted)",
        },
    )

    # a
    css.add_rule("a", **{"color": "var(--ac)"})

    return css


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generiere 3d_8fe323.css")
    parser.add_argument(
        "-o",
        "--output",
        required=True,
        help="Zieldatei für das generierte CSS",
    )
    args = parser.parse_args(argv)

    css = build_css()
    content = css.build()

    with open(args.output, "w", encoding="utf-8") as f:
        f.write(content)

    return 0


if __name__ == "__main__":
    sys.exit(main())
