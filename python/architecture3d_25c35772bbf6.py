#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "09da93024a6e3b47eb388f7f42f34c4e8d5a81b9e93fa92360348c8d45b5940f", "source_sha256": "dbaea8c95e59c0899e7e4b8d3cced26cf954364749b998f1841e8d3d5f745baf", "target_language": "python"}
# architecture3d.css — portiert nach python
# Quelle: css, Projects@TikTok-Live-Companion:site/src/architecture3d.css
# auch in: Projects@vercel/install-and-configure-vercel-s-8vf8rt:site/src/architecture3d.css
# auch in: Projects@vercel/install-and-configure-vercel-w-98sxlo:site/src/architecture3d.css
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

"""Generate architecture3d.css programmatically."""

from __future__ import annotations
import argparse
import sys
from dataclasses import dataclass, field
from typing import Iterable


@dataclass
class Property:
    name: str
    value: str

    def __str__(self) -> str:
        return f"{self.name}: {self.value};"


@dataclass
class Rule:
    selector: str
    properties: list[Property] = field(default_factory=list)

    def add(self, name: str, value: str) -> Rule:
        self.properties.append(Property(name, value))
        return self

    def __str__(self) -> str:
        if not self.properties:
            return ""
        props = "\n".join(f"  {p}" for p in self.properties)
        return f"{self.selector} {{\n{props}\n}}"


@dataclass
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
        inner = "\n\n".join(str(r) for r in self.rules)
        return f"@media {self.condition} {{\n{inner}\n}}"


class Stylesheet:
    def __init__(self) -> None:
        self.rules: list[Rule] = []
        self.media_queries: list[MediaQuery] = []

    def add_rule(self, selector: str) -> Rule:
        rule = Rule(selector)
        self.rules.append(rule)
        return rule

    def add_media(self, condition: str) -> MediaQuery:
        mq = MediaQuery(condition)
        self.media_queries.append(mq)
        return mq

    def __str__(self) -> str:
        parts = [str(r) for r in self.rules if r.properties]
        parts.extend(str(mq) for mq in self.media_queries if mq.rules)
        return "\n\n".join(parts)


def build_stylesheet() -> Stylesheet:
    ss = Stylesheet()

    # :root
    ss.add_rule(":root").add("color-scheme", "light")

    # .architecture-3d-page
    ss.add_rule(".architecture-3d-page").add("min-height", "100vh").add(
        "overflow-x", "hidden"
    ).add("background", "#fffdf9").add("color", "#14223c").add(
        "padding-bottom", "48px"
    )

    # .architecture-3d-header
    ss.add_rule(".architecture-3d-header").add("min-height", "70px").add(
        "display", "flex"
    ).add("align-items", "center").add("justify-content", "space-between").add(
        "gap", "20px"
    ).add("padding", "12px max(22px, calc((100vw - 1240px)/2))").add(
        "border-bottom", "1px solid #d9e2ec"
    ).add("background", "rgba(255,253,249,.96)")

    # .architecture-3d-header a
    ss.add_rule(".architecture-3d-header a").add("color", "#14223c").add(
        "text-decoration", "none"
    ).add("font-weight", "800")

    # .architecture-3d-header b
    ss.add_rule(".architecture-3d-header b").add("color", "#e5384f")

    # .architecture-3d-header nav
    ss.add_rule(".architecture-3d-header nav").add("display", "flex").add(
        "gap", "20px"
    )

    # Shared width/margin for multiple selectors
    for selector in (
        ".architecture-3d-intro",
        ".architecture-3d-workspace",
        ".architecture-3d-legend",
        ".architecture-3d-note",
    ):
        ss.add_rule(selector).add("width", "min(1240px, calc(100% - 36px))").add(
            "margin-inline", "auto"
        )

    # .architecture-3d-intro
    ss.add_rule(".architecture-3d-intro").add("padding", "54px 0 26px")

    # .architecture-3d-intro h1
    ss.add_rule(".architecture-3d-intro h1").add("margin", "5px 0 15px").add(
        "font-size", "clamp(2.35rem, 5vw, 4.3rem)"
    ).add("line-height", "1.02").add("letter-spacing", "-.05em")

    # .architecture-3d-intro > p:last-child
    ss.add_rule(".architecture-3d-intro > p:last-child").add(
        "max-width", "820px"
    ).add("color", "#526078").add("font-size", "1.05rem").add(
        "line-height", "1.7"
    )

    # .architecture-3d-eyebrow
    ss.add_rule(".architecture-3d-eyebrow").add("margin", "0").add(
        "color", "#0c8f9d"
    ).add("font-size", ".73rem").add("font-weight", "900").add(
        "letter-spacing", ".14em"
    )

    # .architecture-3d-workspace
    ss.add_rule(".architecture-3d-workspace").add("display", "grid").add(
        "grid-template-columns", "minmax(0, 1fr) 290px"
    ).add("gap", "18px")

    # .architecture-3d-scene-shell
    ss.add_rule(".architecture-3d-scene-shell").add("min-height", "650px").add(
        "position", "relative"
    ).add("overflow", "hidden").add("border-radius", "16px").add(
        "background", "#0f1729"
    ).add("box-shadow", "0 20px 55px rgba(16,29,52,.22)")

    # .architecture-3d-scene
    ss.add_rule(".architecture-3d-scene").add("position", "absolute").add(
        "inset", "0"
    ).add("opacity", "0").add("transition", "opacity .18s ease").add(
        "touch-action", "pan-y"
    )

    # .architecture-3d-scene.is-ready
    ss.add_rule(".architecture-3d-scene.is-ready").add("opacity", "1")

    # .architecture-3d-scene canvas
    ss.add_rule(".architecture-3d-scene canvas").add("display", "block").add(
        "width", "100%"
    ).add("height", "100%")

    # .architecture-3d-scene:focus-visible
    ss.add_rule(".architecture-3d-scene:focus-visible").add(
        "outline", "3px solid #25c5d2"
    ).add("outline-offset", "-5px")

    # .architecture-3d-fallback
    ss.add_rule(".architecture-3d-fallback").add("position", "absolute").add(
        "inset", "0"
    ).add("width", "100%").add("height", "100%").add(
        "object-fit", "contain"
    ).add("background", "#0f1729")

    # .architecture-3d-controls
    ss.add_rule(".architecture-3d-controls").add("position", "absolute").add(
        "right", "14px"
    ).add("top", "14px").add("display", "flex").add("gap", "8px").add(
        "z-index", "4"
    )

    # .architecture-3d-controls button, .architecture-3d-step button
    for selector in (".architecture-3d-controls button", ".architecture-3d-step button"):
        ss.add_rule(selector).add("min-height", "44px").add(
            "border", "1px solid #60708a"
        ).add("border-radius", "9px").add("background", "rgba(15,23,41,.88)").add(
            "color", "white"
        ).add("padding", "9px 13px").add("font-weight", "800").add(
            "cursor", "pointer"
        )

    # .architecture-3d-inspector
    ss.add_rule(".architecture-3d-inspector").add("align-self", "stretch").add(
        "padding", "24px"
    ).add("border", "1px solid #d4dee8").add("border-radius", "16px").add(
        "background", "white"
    )

    # .architecture-3d-inspector h2
    ss.add_rule(".architecture-3d-inspector h2").add("margin", "9px 0").add(
        "font-size", "1.45rem"
    )

    # .architecture-3d-inspector > p:not(.architecture-3d-eyebrow)
    ss.add_rule(".architecture-3d-inspector > p:not(.architecture-3d-eyebrow)").add(
        "color", "#526078"
    ).add("min-height", "48px")

    # .architecture-3d-inspector dl
    ss.add_rule(".architecture-3d-inspector dl").add("margin", "25px 0")

    # .architecture-3d-inspector dl div
    ss.add_rule(".architecture-3d-inspector dl div").add("padding", "12px 0").add(
        "border-bottom", "1px solid #e2e8f0"
    )

    # .architecture-3d-inspector dt
    ss.add_rule(".architecture-3d-inspector dt").add("color", "#758198").add(
        "font-size", ".74rem"
    ).add("text-transform", "uppercase").add("letter-spacing", ".08em")

    # .architecture-3d-inspector dd
    ss.add_rule(".architecture-3d-inspector dd").add("margin", "4px 0 0").add(
        "font-weight", "800"
    ).add("overflow-wrap", "anywhere")

    # .architecture-3d-step
    ss.add_rule(".architecture-3d-step").add("display", "grid").add(
        "grid-template-columns", "1fr 1fr"
    ).add("gap", "8px")

    # .architecture-3d-step button (overrides background)
    ss.add_rule(".architecture-3d-step button").add("background", "#14223c")

    # .architecture-3d-legend
    ss.add_rule(".architecture-3d-legend").add("display", "flex").add(
        "flex-wrap", "wrap"
    ).add("gap", "24px").add("padding", "23px 0 10px")

    # .architecture-3d-legend span
    ss.add_rule(".architecture-3d-legend span").add("display", "inline-flex").add(
        "align-items", "center"
    ).add("gap", "9px").add("font-size", ".85rem").add("font-weight", "750")

    # .architecture-3d-legend i
    ss.add_rule(".architecture-3d-legend i").add("width", "30px").add(
        "height", "4px"
    ).add("display", "inline-block").add("background", "#25c5d2")

    # .architecture-3d-legend i.audio
    ss.add_rule(".architecture-3d-legend i.audio").add("background", "#ff557a")

    # .architecture-3d-legend i.token
    ss.add_rule(".architecture-3d-legend i.token").add(
        "background",
        "repeating-linear-gradient(90deg,#e9a12d 0 7px,transparent 7px 11px)",
    )

    # .architecture-3d-note
    ss.add_rule(".architecture-3d-note").add("color", "#66758a").add(
        "font-size", ".82rem"
    )

    # Media queries
    mq1 = ss.add_media("(max-width: 820px)")
    mq1.add_rule(".architecture-3d-workspace").add(
        "grid-template-columns", "1fr"
    )
    mq1.add_rule(".architecture-3d-scene-shell").add("min-height", "520px")
    mq1.add_rule(".architecture-3d-inspector").add("order", "2")

    mq2 = ss.add_media("(max-width: 520px)")
    mq2.add_rule(".architecture-3d-header").add("padding-inline", "16px").add(
        "gap", "8px"
    ).add("font-size", ".82rem")
    mq2.add_rule(".architecture-3d-header nav").add("gap", "10px")
    mq2.add_rule(".architecture-3d-intro").add("padding-top", "35px")
    mq2.add_rule(".architecture-3d-intro h1").add(
        "font-size", "clamp(2rem, 10vw, 2.75rem)"
    ).add("overflow-wrap", "anywhere")
    mq2.add_rule(".architecture-3d-intro > p:last-child").add(
        "overflow-wrap", "anywhere"
    )
    mq2.add_rule(".architecture-3d-scene-shell").add("min-height", "460px")
    mq2.add_rule(".architecture-3d-controls").add("left", "10px").add(
        "right", "10px"
    ).add("justify-content", "space-between")
    mq2.add_rule(".architecture-3d-controls button").add("min-width", "44px").add(
        "padding-inline", "8px"
    ).add("font-size", ".77rem")
    mq2.add_rule(".architecture-3d-legend").add("display", "grid").add(
        "gap", "12px"
    )

    mq3 = ss.add_media("(prefers-reduced-motion: reduce)")
    mq3.add_rule(".architecture-3d-scene").add("transition", "none")

    return ss


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Generate architecture3d.css"
    )
    parser.add_argument(
        "-o",
        "--output",
        required=True,
        help="Path to output CSS file",
    )
    args = parser.parse_args(argv)

    stylesheet = build_stylesheet()
    css_output = str(stylesheet)

    with open(args.output, "w", encoding="utf-8") as f:
        f.write(css_output)

    return 0


if __name__ == "__main__":
    sys.exit(main())
