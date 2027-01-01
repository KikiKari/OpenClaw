#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "44ef00bb45c5b632ed0dc33f7fba798b238a31f03a63bcbf4267228244d470c4", "source_sha256": "96e8663e926f71c6b1a355b794bf7ff5344b02ff0653455b4248fc26545b5836", "target_language": "python"}
# OnboardingandProjects_canvablock.html — portiert nach python
# Quelle: html, Manager: OnboardingandProjects_canvablock.html
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

"""Baut aus dem mitgelieferten HTML-Dokument einen Elementbaum und schreibt ihn aus."""

from __future__ import annotations

import argparse
from dataclasses import dataclass, field
from html.parser import HTMLParser
from pathlib import Path


@dataclass
class Node:
    kind: str
    value: str = ""
    attrs: list[tuple[str, str | None]] = field(default_factory=list)
    children: list[Node] = field(default_factory=list)
    self_closing: bool = False


class DocumentParser(HTMLParser):
    VOID_ELEMENTS = {
        "area", "base", "br", "col", "embed", "hr", "img", "input",
        "link", "meta", "param", "source", "track", "wbr",
    }

    def __init__(self) -> None:
        super().__init__(convert_charrefs=False)
        self.root = Node("document")
        self.stack = [self.root]

    def handle_decl(self, decl: str) -> None:
        self.stack[-1].children.append(Node("declaration", decl))

    def handle_comment(self, data: str) -> None:
        self.stack[-1].children.append(Node("comment", data))

    def handle_starttag(
        self, tag: str, attrs: list[tuple[str, str | None]]
    ) -> None:
        node = Node("element", tag, attrs)
        self.stack[-1].children.append(node)
        if tag not in self.VOID_ELEMENTS:
            self.stack.append(node)

    def handle_startendtag(
        self, tag: str, attrs: list[tuple[str, str | None]]
    ) -> None:
        self.stack[-1].children.append(Node("element", tag, attrs, self_closing=True))

    def handle_endtag(self, tag: str) -> None:
        for index in range(len(self.stack) - 1, 0, -1):
            if self.stack[index].value == tag:
                del self.stack[index:]
                return
        self.stack[-1].children.append(Node("endtag", tag))

    def handle_data(self, data: str) -> None:
        self.stack[-1].children.append(Node("text", data))

    def handle_entityref(self, name: str) -> None:
        self.stack[-1].children.append(Node("text", f"&{name};"))

    def handle_charref(self, name: str) -> None:
        self.stack[-1].children.append(Node("text", f"&#{name};"))

    def handle_pi(self, data: str) -> None:
        self.stack[-1].children.append(Node("processing_instruction", data))

    def unknown_decl(self, data: str) -> None:
        self.stack[-1].children.append(Node("unknown_declaration", data))


def quote_attribute(value: str) -> str:
    return '"' + value.replace("&", "&amp;").replace('"', "&quot;") + '"'


def serialize(node: Node) -> str:
    if node.kind == "document":
        return "".join(serialize(child) for child in node.children)
    if node.kind == "text":
        return node.value
    if node.kind == "comment":
        return f"<!--{node.value}-->"
    if node.kind == "declaration":
        return f"<!{node.value}>"
    if node.kind == "unknown_declaration":
        return f"<![{node.value}]>"
    if node.kind == "processing_instruction":
        return f"<?{node.value}>"
    if node.kind == "endtag":
        return f"</{node.value}>"
    if node.kind != "element":
        raise ValueError(f"Unbekannter Knotentyp: {node.kind}")

    attributes = "".join(
        f" {name}" if value is None else f" {name}={quote_attribute(value)}"
        for name, value in node.attrs
    )
    if node.self_closing:
        return f"<{node.value}{attributes}/>"
    contents = "".join(serialize(child) for child in node.children)
    if node.value in DocumentParser.VOID_ELEMENTS:
        return f"<{node.value}{attributes}>"
    return f"<{node.value}{attributes}>{contents}</{node.value}>"


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Erzeugt das HTML-Dokument aus seinem strukturierten Elementbaum."
    )
    parser.add_argument("ausgabe", type=Path, help="Zieldatei für das erzeugte HTML")
    parser.add_argument(
        "--quelle",
        type=Path,
        help="Quelldatei (Standard: OnboardingandProjects_canvablock.html "
        "im aktuellen Verzeichnis oder neben diesem Programm)",
    )
    args = parser.parse_args()

    if args.quelle is not None:
        source_path = args.quelle
    else:
        filename = "OnboardingandProjects_canvablock.html"
        candidates = (Path.cwd() / filename, Path(__file__).resolve().parent / filename)
        source_path = next((candidate for candidate in candidates if candidate.is_file()), candidates[0])

    source = source_path.read_text(encoding="utf-8")
    document = DocumentParser()
    document.feed(source)
    document.close()

    args.ausgabe.parent.mkdir(parents=True, exist_ok=True)
    args.ausgabe.write_text(serialize(document.root), encoding="utf-8", newline="")


if __name__ == "__main__":
    main()
