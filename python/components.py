#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "6670a7e64df573db9a5a653cd0ce4272459abec90099b7671497c0b00bad9d98", "source_sha256": "db924e0690ebb1828086a3647ae073c3959f9a0ddf48814dea75068fb2038ce8", "target_language": "python"}
# components.css — portiert nach python
# Quelle: css, Manager: components.css
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

"""Parse components.css into a stylesheet tree and serialize it to a file."""

from __future__ import annotations

import argparse
from dataclasses import dataclass, field
from pathlib import Path


@dataclass
class Node:
    kind: str
    text: str = ""
    children: list[Node] = field(default_factory=list)
    property: str = ""
    value: str = ""


_RULE_AT_RULES = {
    "container",
    "document",
    "keyframes",
    "-webkit-keyframes",
    "layer",
    "media",
    "scope",
    "starting-style",
    "supports",
}


class CSSParser:
    def __init__(self, source: str) -> None:
        self.source = source
        self.length = len(source)
        self.position = 0

    def parse(self) -> list[Node]:
        return self._parse_items(rule_list=True, stop_at_brace=False)

    def _skip_space(self) -> None:
        while self.position < self.length and self.source[self.position].isspace():
            self.position += 1

    def _read_comment(self) -> Node:
        start = self.position
        end = self.source.find("*/", start + 2)
        if end < 0:
            raise ValueError("Unterminated CSS comment")
        self.position = end + 2
        return Node("comment", self.source[start:self.position])

    def _scan_until(self, delimiters: set[str]) -> tuple[str, str]:
        start = self.position
        quote = ""
        parentheses = 0
        brackets = 0

        while self.position < self.length:
            char = self.source[self.position]

            if quote:
                if char == "\\":
                    self.position += 2
                    continue
                if char == quote:
                    quote = ""
                self.position += 1
                continue

            if self.source.startswith("/*", self.position):
                end = self.source.find("*/", self.position + 2)
                if end < 0:
                    raise ValueError("Unterminated CSS comment")
                self.position = end + 2
                continue

            if char in ("'", '"'):
                quote = char
                self.position += 1
                continue
            if char == "(":
                parentheses += 1
            elif char == ")" and parentheses:
                parentheses -= 1
            elif char == "[":
                brackets += 1
            elif char == "]" and brackets:
                brackets -= 1
            elif char in delimiters and parentheses == 0 and brackets == 0:
                text = self.source[start:self.position]
                self.position += 1
                return text, char

            self.position += 1

        if quote:
            raise ValueError("Unterminated string in CSS")
        return self.source[start:self.position], ""

    def _parse_items(self, *, rule_list: bool, stop_at_brace: bool) -> list[Node]:
        nodes: list[Node] = []

        while self.position < self.length:
            self._skip_space()

            if self.position >= self.length:
                break
            if self.source[self.position] == "}":
                if stop_at_brace:
                    self.position += 1
                    return nodes
                raise ValueError("Unexpected closing brace in CSS")
            if self.source.startswith("/*", self.position):
                nodes.append(self._read_comment())
                continue

            if rule_list:
                prelude, delimiter = self._scan_until({"{", ";", "}"})
                prelude = prelude.strip()

                if delimiter == "}":
                    if stop_at_brace:
                        return nodes
                    raise ValueError("Unexpected closing brace in CSS")
                if delimiter == ";":
                    if prelude:
                        nodes.append(Node("statement", prelude))
                    continue
                if delimiter == "{":
                    at_rule = prelude.startswith("@")
                    if at_rule:
                        name = prelude[1:].split(None, 1)[0].lower()
                        child_rule_list = name in _RULE_AT_RULES
                    else:
                        child_rule_list = False

                    children = self._parse_items(
                        rule_list=child_rule_list,
                        stop_at_brace=True,
                    )
                    nodes.append(
                        Node(
                            "at-rule" if at_rule else "rule",
                            prelude,
                            children,
                        )
                    )
                    continue

                if prelude:
                    nodes.append(Node("statement", prelude))
                break

            chunk, delimiter = self._scan_until({";", "}"})
            chunk = chunk.strip()
            if chunk:
                if chunk.startswith("/*") and chunk.endswith("*/"):
                    nodes.append(Node("comment", chunk))
                else:
                    colon = self._find_declaration_colon(chunk)
                    if colon < 0:
                        nodes.append(Node("raw", chunk))
                    else:
                        nodes.append(
                            Node(
                                "declaration",
                                property=chunk[:colon].strip(),
                                value=chunk[colon + 1 :].strip(),
                            )
                        )

            if delimiter == "}":
                if stop_at_brace:
                    self.position -= 1
                    return nodes
                raise ValueError("Unexpected closing brace in CSS")

        if stop_at_brace:
            raise ValueError("Unclosed CSS block")
        return nodes

    @staticmethod
    def _find_declaration_colon(text: str) -> int:
        quote = ""
        parentheses = 0
        brackets = 0
        index = 0

        while index < len(text):
            char = text[index]

            if quote:
                if char == "\\":
                    index += 2
                    continue
                if char == quote:
                    quote = ""
                index += 1
                continue

            if text.startswith("/*", index):
                end = text.find("*/", index + 2)
                if end < 0:
                    return -1
                index = end + 2
                continue

            if char in ("'", '"'):
                quote = char
            elif char == "(":
                parentheses += 1
            elif char == ")" and parentheses:
                parentheses -= 1
            elif char == "[":
                brackets += 1
            elif char == "]" and brackets:
                brackets -= 1
            elif char == ":" and parentheses == 0 and brackets == 0:
                return index

            index += 1

        return -1


def serialize(nodes: list[Node]) -> str:
    output: list[str] = []

    def emit(items: list[Node], depth: int) -> None:
        indent = "  " * depth

        for node in items:
            if node.kind == "comment":
                output.append(f"{indent}{node.text}")
            elif node.kind == "statement":
                output.append(f"{indent}{node.text};")
            elif node.kind == "declaration":
                output.append(
                    f"{indent}{node.property}: {node.value};"
                )
            elif node.kind == "raw":
                output.append(f"{indent}{node.text}")
            elif node.kind in ("rule", "at-rule"):
                output.append(f"{indent}{node.text} {{")
                emit(node.children, depth + 1)
                output.append(f"{indent}}}")

    emit(nodes, 0)
    return "\n".join(output) + "\n"


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Generate a CSS file by parsing and serializing its stylesheet structure."
    )
    parser.add_argument("output", type=Path, help="Path of the generated CSS file")
    parser.add_argument(
        "--source",
        type=Path,
        default=Path(__file__).resolve().with_name("components.css"),
        help="Source stylesheet (defaults to components.css beside this script)",
    )
    args = parser.parse_args()

    source_text = args.source.read_text(encoding="utf-8")
    stylesheet = CSSParser(source_text).parse()
    generated = serialize(stylesheet)

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(generated, encoding="utf-8")


if __name__ == "__main__":
    main()
