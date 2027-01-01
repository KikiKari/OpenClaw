#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "40b29827ba63263093ce7e8d0b6c53a87fc333f1fa8538a7d0f8556ad894732a", "source_sha256": "ba25e0062f053531eb81db51a723bac0eba81b1baba5991a6851f1aeb7114dd7", "target_language": "python"}
# vision-check.html — portiert nach python
# Quelle: html, Manager: vision-check.html
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

"""Erzeugt die HTML-Datei aus der neben diesem Programm liegenden Quelldatei."""

from __future__ import annotations

import argparse
from html.parser import HTMLParser
from pathlib import Path


class DocumentBuilder(HTMLParser):
    """Erhält HTML-Tags und Inhalte beim strukturellen Einlesen des Dokuments."""

    def __init__(self) -> None:
        super().__init__(convert_charrefs=False)
        self.parts: list[str] = []

    def handle_decl(self, decl: str) -> None:
        self.parts.append(f"<!{decl}>")

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        self.parts.append(self.get_starttag_text())

    def handle_startendtag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        self.parts.append(self.get_starttag_text())

    def handle_endtag(self, tag: str) -> None:
        self.parts.append(f"</{tag}>")

    def handle_data(self, data: str) -> None:
        self.parts.append(data)

    def handle_entityref(self, name: str) -> None:
        self.parts.append(f"&{name};")

    def handle_charref(self, name: str) -> None:
        self.parts.append(f"&#{name};")

    def handle_comment(self, data: str) -> None:
        self.parts.append(f"<!--{data}-->")

    def handle_pi(self, data: str) -> None:
        self.parts.append(f"<?{data}>")


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Erzeugt vision-check.html aus der HTML-Quelldatei."
    )
    parser.add_argument(
        "output",
        type=Path,
        help="Pfad der zu schreibenden HTML-Datei",
    )
    args = parser.parse_args()

    source = Path(__file__).resolve().with_name("vision-check.html")
    document = source.read_text(encoding="utf-8")

    builder = DocumentBuilder()
    builder.feed(document)
    builder.close()

    args.output.write_text("".join(builder.parts), encoding="utf-8")


if __name__ == "__main__":
    main()
