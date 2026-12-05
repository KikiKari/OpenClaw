#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "e1b695a991db901179683fa8787755979839ddee9fcbe87b1efa094f2b35381a", "source_sha256": "735fe4b2c74b10f265f715cd4e85d574f46a7132d2e592703b5e712888470105", "target_language": "python"}
# index.html — portiert nach python
# Quelle: html, OpenClaw@main:index.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

"""Erzeugt die Startseite index.html der OpenClaw-Web-App."""

from __future__ import annotations

import argparse
from html import escape
from pathlib import Path
from typing import Sequence

INDENT = "  "
MAX_WIDTH = 80


class Node:
    """Basisklasse aller Knoten des Dokumentbaums."""

    def render(self, level: int = 0) -> list[str]:
        raise NotImplementedError


class Raw(Node):
    """Bereits fertig formatierter Text, z. B. die DOCTYPE-Deklaration."""

    def __init__(self, text: str) -> None:
        self.text = text

    def render(self, level: int = 0) -> list[str]:
        return [INDENT * level + self.text]


class Text(Node):
    """Textinhalt eines Elements; wird beim Rendern maskiert."""

    def __init__(self, text: str) -> None:
        self.text = text

    def render(self, level: int = 0) -> list[str]:
        return [INDENT * level + escape(self.text)]


class Comment(Node):
    """HTML-Kommentar; der Inhalt bleibt unmaskiert."""

    def __init__(self, text: str) -> None:
        self.text = text

    def render(self, level: int = 0) -> list[str]:
        pad = INDENT * level
        lines = [pad + "<!--"]
        for line in self.text.splitlines():
            lines.append(pad + INDENT + line if line else "")
        lines.append(pad + "-->")
        return lines


class Element(Node):
    """Ein HTML-Element mit Attributen und Kindknoten."""

    def __init__(
        self,
        tag: str,
        attrs: Sequence[tuple[str, str]] | None = None,
        children: Sequence[Node] | None = None,
        void: bool = False,
    ) -> None:
        self.tag = tag
        self.attrs = list(attrs or [])
        self.children = list(children or [])
        self.void = void

    def _inline_attrs(self) -> str:
        return "".join(
            f' {name}="{escape(value, quote=True)}"' for name, value in self.attrs
        )

    def _attr_lines(self, pad: str) -> list[str]:
        return [
            f'{pad}{name}="{escape(value, quote=True)}"'
            for name, value in self.attrs
        ]

    def render(self, level: int = 0) -> list[str]:
        pad = INDENT * level
        attrs = self._inline_attrs()

        if self.void:
            one_line = f"{pad}<{self.tag}{attrs} />"
            if len(one_line) <= MAX_WIDTH:
                return [one_line]
            return (
                [f"{pad}<{self.tag}"]
                + self._attr_lines(pad + INDENT)
                + [f"{pad}/>"]
            )

        if not self.children:
            return [f"{pad}<{self.tag}{attrs}></{self.tag}>"]

        if len(self.children) == 1 and isinstance(self.children[0], Text):
            one_line = (
                f"{pad}<{self.tag}{attrs}>"
                f"{escape(self.children[0].text)}</{self.tag}>"
            )
            if len(one_line) <= MAX_WIDTH:
                return [one_line]

        opening = f"{pad}<{self.tag}{attrs}>"
        if self.attrs and len(opening) > MAX_WIDTH:
            lines = (
                [f"{pad}<{self.tag}"]
                + self._attr_lines(pad + INDENT)
                + [f"{pad}>"]
            )
        else:
            lines = [opening]

        for child in self.children:
            lines.extend(child.render(level + 1))
        lines.append(f"{pad}</{self.tag}>")
        return lines


class Document:
    """Wurzel des Dokuments: eine Folge von Knoten auf oberster Ebene."""

    def __init__(self, nodes: Sequence[Node]) -> None:
        self.nodes = list(nodes)

    def render(self) -> str:
        lines: list[str] = []
        for node in self.nodes:
            lines.extend(node.render(0))
        return "\n".join(lines) + "\n"


def build_document() -> Document:
    """Baut den vollstaendigen Dokumentbaum der index.html auf."""

    head = Element(
        "head",
        children=[
            Element("meta", attrs=[("charset", "utf-8")], void=True),
            Element(
                "link",
                attrs=[("rel", "icon"), ("href", "/favicon.ico")],
                void=True,
            ),
            Element(
                "meta",
                attrs=[
                    ("name", "viewport"),
                    ("content", "width=device-width, initial-scale=1"),
                ],
                void=True,
            ),
            Element(
                "meta",
                attrs=[("name", "theme-color"), ("content", "#0b1020")],
                void=True,
            ),
            Element(
                "meta",
                attrs=[
                    ("name", "description"),
                    (
                        "content",
                        "OpenClaw Startseite für Repository, Dokumentation "
                        "und Frontend-Branch.",
                    ),
                ],
                void=True,
            ),
            Element(
                "link",
                attrs=[("rel", "apple-touch-icon"), ("href", "/logo192.png")],
                void=True,
            ),
            Comment(
                "manifest.json provides metadata used when your web app is "
                "installed on a\n"
                "user's mobile device or desktop. See "
                "https://developers.google.com/web/fundamentals/web-app-manifest/"
            ),
            Element(
                "link",
                attrs=[("rel", "manifest"), ("href", "/manifest.json")],
                void=True,
            ),
            Element("title", children=[Text("OpenClaw")]),
        ],
    )

    body = Element(
        "body",
        children=[
            Element(
                "noscript",
                children=[Text("You need to enable JavaScript to run this app.")],
            ),
            Element("div", attrs=[("id", "root")]),
            Comment(
                "This HTML file is a template.\n"
                "If you open it directly in the browser, you will see an "
                "empty page.\n"
                "\n"
                "You can add webfonts, meta tags, or analytics to this file.\n"
                "The build step will place the bundled scripts into the "
                "<body> tag.\n"
                "\n"
                "To begin the development, run `npm start` or `yarn start`.\n"
                "To create a production bundle, use `npm run build` or "
                "`yarn build`."
            ),
        ],
    )

    script = Element(
        "script",
        attrs=[("type", "module"), ("src", "/src/index.jsx")],
    )

    html = Element(
        "html",
        attrs=[("lang", "de")],
        children=[head, body, script],
    )

    return Document([Raw("<!DOCTYPE html>"), html])


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Erzeugt die index.html der OpenClaw-Web-App."
    )
    parser.add_argument(
        "ziel",
        nargs="?",
        default="index.html",
        help="Pfad der zu schreibenden HTML-Datei (Standard: index.html)",
    )
    args = parser.parse_args(argv)

    ziel = Path(args.ziel)
    if not ziel.parent.exists():
        ziel.parent.mkdir(parents=True, exist_ok=True)
    ziel.write_text(build_document().render(), encoding="utf-8", newline="\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
