#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "cf52ace636031724b2bd0b861a304002a248d93191294416468d9b920af1e800", "source_sha256": "e4d5b1fa48d2b5a4217f71d055a55ecd8a55948c9ae0209e4af86e6ed10174f1", "target_language": "python"}
# firstscript.css — portiert nach python
# Quelle: css, Projects@abstractions:css/firstscript.css
# Erzeugt: 2026-12-23 durch ABSTRACTIONS_MANAGER.py

"""Generate firstscript.css programmatically."""

import argparse
import sys
from dataclasses import dataclass, field
from typing import Dict, List, Optional


@dataclass
class CSSRule:
    selector: str
    properties: Dict[str, str] = field(default_factory=dict)
    comments: List[str] = field(default_factory=list)


@dataclass
class CSSStylesheet:
    rules: List[CSSRule] = field(default_factory=list)
    header_comments: List[str] = field(default_factory=list)

    def add_rule(self, selector: str, properties: Dict[str, str], comments: Optional[List[str]] = None) -> None:
        self.rules.append(CSSRule(selector, properties, comments or []))

    def to_string(self) -> str:
        lines = []
        for comment in self.header_comments:
            lines.append(f"/* {comment} */")
        if self.header_comments:
            lines.append("")

        for rule in self.rules:
            for comment in rule.comments:
                lines.append(f"/* {comment} */")
            lines.append(f"{rule.selector} {{")
            for prop, value in rule.properties.items():
                lines.append(f"  {prop}: {value};")
            lines.append("}")
            lines.append("")

        return "\n".join(lines).rstrip() + "\n"


def build_stylesheet() -> CSSStylesheet:
    sheet = CSSStylesheet()

    sheet.header_comments = [
        'abstraction-provenance: {"artifact_sha256": "96b664068d24498cde08efac2d1c8d644aaa88ad0001ead86722bc09a1e5d1db", "source_sha256": "4f983e18647beafe2b9b2b47b22a387ea65bb995eabb76e5206fc5b0ebb175d2", "target_language": "css"}',
        "firstscript.html — portiert nach css",
        "Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/eggdrop/firstscript.html",
        "auch in: OpenClaw@gateway2:skills/scripting-utils/references/eggdrop/firstscript.html",
        "Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py",
    ]

    sheet.add_rule("body", {
        "margin": "0",
        "padding": "0",
        "font-family": "sans-serif",
    })

    sheet.add_rule(".header-wrapper", {
        "role": "banner",
    })

    sheet.add_rule(".header", {
        "display": "flex",
        "justify-content": "space-between",
        "align-items": "center",
        "padding": "10px",
    })

    sheet.add_rule(".headertitle a", {
        "text-decoration": "none",
        "color": "inherit",
    })

    sheet.add_rule(".rel", {
        "role": "navigation",
        "aria-label": "related navigation",
    })

    sheet.add_rule(".content-wrapper", {
        "display": "flex",
    })

    sheet.add_rule(".content", {
        "display": "flex",
    })

    sheet.add_rule(".sidebar", {
        "width": "250px",
        "padding": "20px",
    })

    sheet.add_rule(".sidebar h3", {
        "margin-top": "1.5em",
    })

    sheet.add_rule(".sidebar ul", {
        "list-style-type": "none",
        "padding-left": "0",
    })

    sheet.add_rule(".sidebar li", {
        "margin-bottom": "5px",
    })

    sheet.add_rule(".sidebar .toctree-l1 a", {
        "text-decoration": "none",
    })

    sheet.add_rule(".sidebar .toctree-l1.current a", {
        "font-weight": "bold",
    })

    sheet.add_rule(".sidebar .caption", {
        "role": "heading",
        "font-weight": "bold",
        "margin-top": "20px",
    })

    sheet.add_rule(".search", {
        "margin-top": "10px",
    })

    sheet.add_rule('.search input[type="text"]', {
        "width": "100%",
        "box-sizing": "border-box",
    })

    sheet.add_rule(".document", {
        "flex-grow": "1",
        "padding": "20px",
    })

    sheet.add_rule(".documentwrapper", {
        "display": "flex",
    })

    sheet.add_rule(".bodywrapper", {
        "flex-grow": "1",
    })

    sheet.add_rule(".body", {
        "role": "main",
    })

    sheet.add_rule(".section", {
        "margin-bottom": "30px",
    })

    sheet.add_rule(".section h1", {
        "border-bottom": "1px solid #ccc",
        "padding-bottom": "10px",
    })

    sheet.add_rule(".highlight-default", {
        "background-color": "#f5f5f5",
        "padding": "10px",
        "overflow-x": "auto",
    })

    sheet.add_rule(".highlight pre", {
        "margin": "0",
        "white-space": "pre",
    })

    sheet.add_rule(".footer-wrapper", {
        "clear": "both",
    })

    sheet.add_rule(".footer", {
        "display": "flex",
        "justify-content": "space-between",
        "align-items": "center",
        "padding": "10px",
        "border-top": "1px solid #ccc",
    })

    sheet.add_rule(".footer .left", {
        "flex": "1",
    })

    sheet.add_rule(".footer .right", {
        "flex": "1",
        "text-align": "right",
    })

    sheet.add_rule(".clearer", {
        "clear": "both",
    })

    return sheet


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate firstscript.css")
    parser.add_argument("output", help="Output file path")
    args = parser.parse_args()

    stylesheet = build_stylesheet()
    css_content = stylesheet.to_string()

    try:
        with open(args.output, "w", encoding="utf-8") as f:
            f.write(css_content)
    except OSError as e:
        print(f"Error writing to {args.output}: {e}", file=sys.stderr)
        return 1

    return 0


if __name__ == "__main__":
    sys.exit(main())
