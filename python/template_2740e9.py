#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "0d655b53eca1754180adfdfb04bb75f4d6eba10de327cf7ff4a5832411c2a954", "source_sha256": "2740e97cee85e0083e80c70f1e4156341b17fda711b7f6f6ed7d93c5e6c2beab", "target_language": "python"}
# template.html — portiert nach python
# Quelle: html, Manager: template.html
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

from __future__ import annotations

import argparse
import html
from dataclasses import dataclass, field
from pathlib import Path
from typing import TypeAlias


@dataclass
class Raw:
    value: str


@dataclass
class Comment:
    value: str


@dataclass
class Element:
    tag: str
    attrs: dict[str, str] = field(default_factory=dict)
    children: list[Content] = field(default_factory=list)


Content: TypeAlias = str | Raw | Comment | Element

VOID_ELEMENTS = {"meta", "input", "img"}


def element(
    tag: str, attrs: dict[str, str] | None = None, *children: Content
) -> Element:
    return Element(tag, attrs or {}, list(children))


def render_inline(content: Content) -> str:
    if isinstance(content, Raw):
        return content.value
    if isinstance(content, Comment):
        return f"<!-- {content.value} -->"
    if isinstance(content, str):
        return html.escape(content, quote=False)

    attrs = "".join(
        f' {name}="{html.escape(value, quote=True)}"'
        for name, value in content.attrs.items()
    )
    if content.tag in VOID_ELEMENTS:
        return f"<{content.tag}{attrs} />"
    children = "".join(render_inline(child) for child in content.children)
    return f"<{content.tag}{attrs}>{children}</{content.tag}>"


def render(content: Content, depth: int = 0) -> str:
    indent = "  " * depth

    if isinstance(content, Comment):
        return f"{indent}<!-- {content.value} -->"
    if isinstance(content, Raw):
        return f"{indent}{content.value}"
    if isinstance(content, str):
        return f"{indent}{html.escape(content, quote=False)}"

    attrs = "".join(
        f' {name}="{html.escape(value, quote=True)}"'
        for name, value in content.attrs.items()
    )
    opening = f"{indent}<{content.tag}{attrs}"
    if content.tag in VOID_ELEMENTS:
        return f"{opening} />"
    if not content.children:
        return f"{opening}></{content.tag}>"

    if len(content.children) == 1 and isinstance(content.children[0], Raw):
        raw_value = content.children[0].value
        return f"{opening}>\n{indent}  {raw_value}\n{indent}</{content.tag}>"

    if all(isinstance(child, str) for child in content.children):
        text = "".join(html.escape(child, quote=False) for child in content.children)
        return f"{opening}>{text}</{content.tag}>"

    if any(isinstance(child, (str, Raw)) for child in content.children):
        inner = "".join(render_inline(child) for child in content.children)
        return f"{opening}>{inner}</{content.tag}>"

    children = "\n".join(render(child, depth + 1) for child in content.children)
    return f"{opening}>\n{children}\n{indent}</{content.tag}>"


def build_document() -> Element:
    hamburger_icon = element(
        "svg",
        {
            "width": "14",
            "height": "14",
            "viewBox": "0 0 24 24",
            "fill": "currentColor",
            "stroke": "none",
        },
        element("circle", {"cx": "6", "cy": "6", "r": "2.5"}),
        element("circle", {"cx": "6", "cy": "18", "r": "2.5"}),
        element("circle", {"cx": "18", "cy": "12", "r": "2.5"}),
        element("rect", {"x": "5", "y": "6", "width": "2", "height": "12"}),
        element("path", {"d": "M6 12h10c1 0 2 0 2-2V8"}),
    )

    sidebar_filters = element(
        "div",
        {"class": "sidebar-filters"},
        element(
            "button",
            {
                "class": "filter-btn active",
                "data-filter": "default",
                "title": "Hide settings entries",
            },
            "Default",
        ),
        element(
            "button",
            {
                "class": "filter-btn",
                "data-filter": "no-tools",
                "title": "Default minus tool results",
            },
            "No-tools",
        ),
        element(
            "button",
            {
                "class": "filter-btn",
                "data-filter": "user-only",
                "title": "Only user messages",
            },
            "User",
        ),
        element(
            "button",
            {
                "class": "filter-btn",
                "data-filter": "labeled-only",
                "title": "Only labeled entries",
            },
            "Labeled",
        ),
        element(
            "button",
            {
                "class": "filter-btn",
                "data-filter": "all",
                "title": "Show everything",
            },
            "All",
        ),
        element(
            "button",
            {"class": "sidebar-close", "id": "sidebar-close", "title": "Close"},
            "✕",
        ),
    )

    sidebar = element(
        "aside",
        {"id": "sidebar"},
        element(
            "div",
            {"class": "sidebar-header"},
            element(
                "div",
                {"class": "sidebar-controls"},
                element(
                    "input",
                    {
                        "type": "text",
                        "class": "sidebar-search",
                        "id": "tree-search",
                        "placeholder": "Search...",
                    },
                ),
            ),
            sidebar_filters,
        ),
        element("div", {"class": "tree-container", "id": "tree-container"}),
        element("div", {"class": "tree-status", "id": "tree-status"}),
    )

    return element(
        "html",
        {"lang": "en"},
        element(
            "head",
            {},
            element("meta", {"charset": "UTF-8"}),
            element(
                "meta",
                {
                    "name": "viewport",
                    "content": "width=device-width, initial-scale=1.0",
                },
            ),
            element("title", {}, "Session Export"),
            element("style", {}, Raw("{{CSS}}")),
        ),
        element(
            "body",
            {},
            element(
                "button",
                {"id": "hamburger", "title": "Open sidebar"},
                hamburger_icon,
            ),
            element("div", {"id": "sidebar-overlay"}),
            element(
                "div",
                {"id": "app"},
                sidebar,
                element(
                    "main",
                    {"id": "content"},
                    element("div", {"id": "header-container"}),
                    element("div", {"id": "messages"}),
                ),
                element(
                    "div",
                    {"id": "image-modal", "class": "image-modal"},
                    element("img", {"id": "modal-image", "src": "", "alt": ""}),
                ),
            ),
            element(
                "script",
                {"id": "session-data", "type": "application/json"},
                Raw("{{SESSION_DATA}}"),
            ),
            Comment("Vendored libraries"),
            element("script", {}, Raw("{{ MARKED_JS; }}")),
            Comment("highlight.js"),
            element("script", {}, Raw("{{ HIGHLIGHT_JS; }}")),
            Comment("Main application code"),
            element("script", {}, Raw("{{ JS; }}")),
        ),
    )


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Erzeugt das Session-Export-HTML-Dokument."
    )
    parser.add_argument("output", type=Path, help="Datei, in die das HTML geschrieben wird")
    args = parser.parse_args()

    document = "<!doctype html>\n" + render(build_document()) + "\n"
    with args.output.open("w", encoding="utf-8", newline="\n") as output_file:
        output_file.write(document)


if __name__ == "__main__":
    main()
