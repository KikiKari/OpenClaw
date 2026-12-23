#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "23947e8aa4fab12ac950e35ad1f5d08cb6ae04a457cd3df28b9450eccb7b6e4f", "source_sha256": "fce23ec10c43acef00ba36b3975889539f87b908bd4cfce77616443d2b5f569e", "target_language": "python"}
# icon-controls.css — portiert nach python
# Quelle: css, Projects@TikTok-Live-Companion:plugin-source/browser-extension/icon-controls.css
# auch in: Projects@vercel/install-and-configure-vercel-s-8vf8rt:plugin-source/browser-extension/icon-controls.css
# Erzeugt: 2026-12-23 durch ABSTRACTIONS_MANAGER.py

"""Generate icon-controls.css from a structured representation."""

from __future__ import annotations

import argparse
import sys
from dataclasses import dataclass, field
from typing import Iterable


@dataclass(frozen=True)
class Declaration:
    property: str
    value: str

    def to_css(self, indent: str = "") -> str:
        return f"{indent}{self.property}:{self.value};"


@dataclass(frozen=True)
class Rule:
    selector: str
    declarations: tuple[Declaration, ...] = field(default_factory=tuple)

    def to_css(self, indent: str = "") -> str:
        if not self.declarations:
            return ""
        lines = [f"{indent}{self.selector} {{"]
        for decl in self.declarations:
            lines.append(decl.to_css(indent + "  "))
        lines.append(f"{indent}}}")
        return "\n".join(lines)


@dataclass(frozen=True)
class Stylesheet:
    rules: tuple[Rule, ...] = field(default_factory=tuple)

    def to_css(self) -> str:
        return "\n\n".join(rule.to_css() for rule in self.rules if rule.declarations)


ICON_NAMES = (
    "auto-chat-refresh-counter",
    "browser",
    "captions",
    "chat-counter",
    "fullscreen",
    "mute",
    "off",
    "on",
    "pip",
    "play",
    "player",
    "protection-slider",
    "recommendation-counter",
    "report",
    "reset",
    "settings",
    "status",
    "stop",
    "unmute",
    "volume-slider",
)

ICON_STYLES = ("plastisch", "glass", "linear")


def build_icon_variable_rules() -> Iterable[Rule]:
    for style in ICON_STYLES:
        declarations = []
        for name in ICON_NAMES:
            var_name = f"--icon-{name}"
            url = f'url("icons/{style}/{name}.png")'
            declarations.append(Declaration(var_name, url))
        selector = f'html[data-icon-style="{style}"]'
        yield Rule(selector, tuple(declarations))


def build_common_rules() -> Iterable[Rule]:
    # button[data-control-icon]::before, .control-icon::before
    yield Rule(
        "button[data-control-icon]::before,.control-icon::before",
        (
            Declaration("content", '""'),
            Declaration("display", "inline-block"),
            Declaration("width", "32px"),
            Declaration("height", "32px"),
            Declaration("flex", "0 0 32px"),
            Declaration("background", "var(--control-icon) center/contain no-repeat"),
            Declaration("vertical-align", "middle"),
            Declaration("margin-inline-end", "0"),
            Declaration("pointer-events", "none"),
        ),
    )

    # button[data-control-icon]
    yield Rule(
        "button[data-control-icon]",
        (
            Declaration("min-height", "44px"),
            Declaration("min-width", "44px"),
            Declaration("font-size", "0"),
            Declaration("display", "inline-flex"),
            Declaration("align-items", "center"),
            Declaration("justify-content", "center"),
        ),
    )

    # button[data-control-icon][hidden]
    yield Rule(
        "button[data-control-icon][hidden]",
        (Declaration("display", "none"),),
    )

    # input[type="checkbox"]
    yield Rule(
        'input[type="checkbox"]',
        (
            Declaration("appearance", "none"),
            Declaration("-webkit-appearance", "none"),
            Declaration("width", "44px"),
            Declaration("height", "44px"),
            Declaration("min-width", "44px"),
            Declaration("border", "0"),
            Declaration("background", "var(--icon-off) center/40px no-repeat"),
            Declaration("cursor", "pointer"),
            Declaration("vertical-align", "middle"),
        ),
    )

    # input[type="checkbox"]:checked
    yield Rule(
        'input[type="checkbox"]:checked',
        (Declaration("background-image", "var(--icon-on)"),),
    )

    # input[type="checkbox"]:focus-visible, button[data-control-icon]:focus-visible
    yield Rule(
        'input[type="checkbox"]:focus-visible,button[data-control-icon]:focus-visible',
        (
            Declaration("outline", "2px solid #1769df"),
            Declaration("outline-offset", "2px"),
        ),
    )

    # input[type="checkbox"]:disabled
    yield Rule(
        'input[type="checkbox"]:disabled',
        (
            Declaration("opacity", ".45"),
            Declaration("cursor", "default"),
        ),
    )

    # .control-icon
    yield Rule(
        ".control-icon",
        (
            Declaration("display", "inline-flex"),
            Declaration("align-items", "center"),
        ),
    )

    # input[type="range"]
    yield Rule(
        'input[type="range"]',
        (Declaration("min-height", "32px"),),
    )

    # .icon-style-setting
    yield Rule(
        ".icon-style-setting",
        (
            Declaration("display", "flex"),
            Declaration("align-items", "center"),
            Declaration("gap", "8px"),
        ),
    )


def build_control_icon_mapping_rules() -> Iterable[Rule]:
    for name in ICON_NAMES:
        selector = f'[data-control-icon="{name}"]'
        var = f"var(--icon-{name})"
        yield Rule(selector, (Declaration("--control-icon", var),))


def build_stylesheet() -> Stylesheet:
    rules = []
    rules.extend(build_icon_variable_rules())
    rules.extend(build_common_rules())
    rules.extend(build_control_icon_mapping_rules())
    return Stylesheet(tuple(rules))


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Generate icon-controls.css from structured data."
    )
    parser.add_argument(
        "output",
        nargs="?",
        default="icon-controls.css",
        help="Path to write the generated CSS (default: icon-controls.css)",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    stylesheet = build_stylesheet()
    css = stylesheet.to_css()
    try:
        with open(args.output, "w", encoding="utf-8") as f:
            f.write(css)
    except OSError as e:
        print(f"Error writing {args.output}: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
