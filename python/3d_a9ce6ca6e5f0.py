#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "5cc2b894b70c55ced0f4c242e4d3524a37d40cb0550fcf2bb9adcee9572d8579", "source_sha256": "77f32f8d00a7c0f8387135a3233e4f5f03342f3470c47ea503d8081f71b8c9fd", "target_language": "python"}
# 3d.css — portiert nach python
# Quelle: css, Projects@abstractions:css/3d.css
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
"""
Generiert die 3d.css Datei strukturell aus Python-Datenstrukturen.
"""

import argparse
import sys
from dataclasses import dataclass, field
from typing import Any


@dataclass
class CSSRule:
    selector: str
    properties: dict[str, str] = field(default_factory=dict)
    children: list["CSSRule"] = field(default_factory=list)
    is_media: bool = False
    media_condition: str = ""

    def to_css(self, indent: int = 0) -> str:
        spaces = "  " * indent
        lines = []

        if self.is_media:
            lines.append(f"{spaces}@media {self.media_condition} {{")
            for child in self.children:
                lines.append(child.to_css(indent + 1))
            lines.append(f"{spaces}}}")
        else:
            props = " ".join(f"{k}:{v};" for k, v in self.properties.items())
            if self.children:
                lines.append(f"{spaces}{self.selector} {{")
                for child in self.children:
                    lines.append(child.to_css(indent + 1))
                lines.append(f"{spaces}}}")
            else:
                lines.append(f"{spaces}{self.selector}{{{props}}}")

        return "\n".join(lines)


def build_stylesheet() -> list[CSSRule]:
    rules: list[CSSRule] = []

    # :root light theme
    root_light = CSSRule(
        selector=":root",
        properties={
            "--bg": "#fbfaf7",
            "--panel": "#fff",
            "--line": "#e6e3dc",
            "--text": "#16191d",
            "--muted": "#5f6773",
            "--ac": "#6d5bd0",
            "--buehne": "#0e1420",
            "--buehne-line": "#1d2739",
            "color-scheme": "light",
        },
    )
    rules.append(root_light)

    # @media dark theme
    root_dark = CSSRule(
        selector=":root",
        properties={
            "--bg": "#0f1115",
            "--panel": "#171a21",
            "--line": "#262b36",
            "--text": "#f2f4f8",
            "--muted": "#9aa3b2",
            "color-scheme": "dark",
        },
    )
    media_dark = CSSRule(
        selector="",
        is_media=True,
        media_condition="(prefers-color-scheme: dark)",
        children=[root_dark],
    )
    rules.append(media_dark)

    # Universal box-sizing
    rules.append(CSSRule(selector="*", properties={"box-sizing": "border-box"}))

    # body
    rules.append(
        CSSRule(
            selector="body",
            properties={
                "margin": "0",
                "background": "var(--bg)",
                "color": "var(--text)",
                "font": '15px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif',
            },
        )
    )

    # .wrap
    rules.append(
        CSSRule(
            selector=".wrap",
            properties={
                "max-width": "1240px",
                "margin": "0 auto",
                "padding": "34px 22px 60px",
            },
        )
    )

    # .technik
    rules.append(
        CSSRule(
            selector=".technik",
            properties={
                "font-size": "12px",
                "font-weight": "700",
                "letter-spacing": ".1em",
                "text-transform": "uppercase",
                "color": "var(--ac)",
                "margin": "0 0 10px",
            },
        )
    )

    # h1
    rules.append(
        CSSRule(
            selector="h1",
            properties={
                "font-size": "clamp(30px,5vw,52px)",
                "line-height": "1.05",
                "margin": "0 0 14px",
                "letter-spacing": "-.03em",
            },
        )
    )

    # .lede
    rules.append(
        CSSRule(
            selector=".lede",
            properties={
                "font-size": "16.5px",
                "color": "var(--muted)",
                "max-width": "62ch",
                "margin": "0 0 26px",
            },
        )
    )

    # .raster
    rules.append(
        CSSRule(
            selector=".raster",
            properties={
                "display": "grid",
                "grid-template-columns": "minmax(0,1fr) 288px",
                "gap": "18px",
                "align-items": "start",
            },
        )
    )

    # @media max-width 880px for .raster
    raster_mobile = CSSRule(
        selector=".raster",
        properties={"grid-template-columns": "1fr"},
    )
    media_raster = CSSRule(
        selector="",
        is_media=True,
        media_condition="(max-width:880px)",
        children=[raster_mobile],
    )
    rules.append(media_raster)

    # .buehne
    rules.append(
        CSSRule(
            selector=".buehne",
            properties={
                "position": "relative",
                "background": "var(--buehne)",
                "border-radius": "14px",
                "overflow": "hidden",
                "min-height": "520px",
                "aspect-ratio": "16/11",
            },
        )
    )

    # .buehne canvas
    rules.append(
        CSSRule(
            selector=".buehne canvas",
            properties={"display": "block", "width": "100%", "height": "100%"},
        )
    )

    # .knoepfe
    rules.append(
        CSSRule(
            selector=".knoepfe",
            properties={
                "position": "absolute",
                "top": "14px",
                "right": "14px",
                "display": "flex",
                "gap": "8px",
                "z-index": "2",
            },
        )
    )

    # button base
    rules.append(
        CSSRule(
            selector="button",
            properties={
                "font": "inherit",
                "font-size": "14px",
                "font-weight": "600",
                "padding": "9px 14px",
                "border-radius": "9px",
                "border": "1px solid var(--line)",
                "background": "var(--panel)",
                "color": "var(--text)",
                "cursor": "pointer",
            },
        )
    )

    # button:hover
    rules.append(
        CSSRule(
            selector="button:hover",
            properties={"border-color": "var(--ac)"},
        )
    )

    # button[aria-pressed="true"]
    rules.append(
        CSSRule(
            selector='button[aria-pressed="true"]',
            properties={
                "background": "var(--ac)",
                "border-color": "var(--ac)",
                "color": "#fff",
            },
        )
    )

    # .karte
    rules.append(
        CSSRule(
            selector=".karte",
            properties={
                "background": "var(--panel)",
                "border": "1px solid var(--line)",
                "border-radius": "14px",
                "padding": "20px",
            },
        )
    )

    # .karte h2
    rules.append(
        CSSRule(
            selector=".karte h2",
            properties={
                "font-size": "11px",
                "font-weight": "700",
                "letter-spacing": ".09em",
                "text-transform": "uppercase",
                "color": "var(--muted)",
                "margin": "0 0 12px",
            },
        )
    )

    # .karte h3
    rules.append(
        CSSRule(
            selector=".karte h3",
            properties={
                "font-size": "23px",
                "margin": "0 0 4px",
                "letter-spacing": "-.02em",
            },
        )
    )

    # .karte .sub
    rules.append(
        CSSRule(
            selector=".karte .sub",
            properties={
                "color": "var(--muted)",
                "margin": "0 0 18px",
                "font-size": "14.5px",
            },
        )
    )

    # .feld
    rules.append(
        CSSRule(
            selector=".feld",
            properties={
                "border-top": "1px solid var(--line)",
                "padding": "12px 0 0",
                "margin": "0 0 12px",
            },
        )
    )

    # .feld dt
    rules.append(
        CSSRule(
            selector=".feld dt",
            properties={
                "font-size": "11px",
                "font-weight": "700",
                "letter-spacing": ".08em",
                "text-transform": "uppercase",
                "color": "var(--muted)",
                "margin": "0 0 3px",
            },
        )
    )

    # .feld dd
    rules.append(
        CSSRule(
            selector=".feld dd",
            properties={"margin": "0", "font-weight": "600"},
        )
    )

    # .blaettern
    rules.append(
        CSSRule(
            selector=".blaettern",
            properties={"display": "flex", "gap": "8px", "margin-top": "16px"},
        )
    )

    # .blaettern button
    rules.append(
        CSSRule(
            selector=".blaettern button",
            properties={"flex": "1", "text-align": "center", "line-height": "1.25", "padding": "11px 8px"},
        )
    )

    # .legende
    rules.append(
        CSSRule(
            selector=".legende",
            properties={
                "display": "flex",
                "gap": "22px",
                "flex-wrap": "wrap",
                "margin": "16px 0 0",
                "font-size": "13.5px",
                "color": "var(--muted)",
            },
        )
    )

    # .legende span
    rules.append(
        CSSRule(
            selector=".legende span",
            properties={"display": "inline-flex", "align-items": "center", "gap": "9px"},
        )
    )

    # .strich
    rules.append(
        CSSRule(
            selector=".strich",
            properties={
                "width": "30px",
                "height": "0",
                "border-top-width": "3px",
                "border-top-style": "solid",
                "display": "inline-block",
            },
        )
    )

    # .fuss
    rules.append(
        CSSRule(
            selector=".fuss",
            properties={
                "margin": "14px 0 0",
                "font-size": "13px",
                "color": "var(--muted)",
                "max-width": "80ch",
            },
        )
    )

    # .fehler
    rules.append(
        CSSRule(
            selector=".fehler",
            properties={"padding": "40px", "text-align": "center", "color": "var(--muted)"},
        )
    )

    # a
    rules.append(CSSRule(selector="a", properties={"color": "var(--ac)"}))

    return rules


def generate_css() -> str:
    header = """/* abstraction-provenance: {"artifact_sha256": "b19f0892bbfb0737bd3f85b00419d84851499531edc000a1d931d93703697507", "source_sha256": "1af3533731f49a592a9bf1403bd2219e023d0d8fc974ae8ed0223565071239ed", "target_language": "css"} */
/* 3d.html — portiert nach css */
/* Quelle: html, Projects@MCP-Server-Monitor:public/3d.html */
/* Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py */
"""
    rules = build_stylesheet()
    body = "\n\n".join(rule.to_css() for rule in rules)
    return header + body + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description="Generiere 3d.css aus Python-Struktur")
    parser.add_argument(
        "-o",
        "--output",
        default="3d.css",
        help="Zieldatei (Standard: 3d.css)",
    )
    args = parser.parse_args()

    css_content = generate_css()

    with open(args.output, "w", encoding="utf-8") as f:
        f.write(css_content)

    print(f"CSS geschrieben nach {args.output}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
