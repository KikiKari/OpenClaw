#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "97d9db459efa52054ef3cfb5ff5007f159c380e200955d5c127e4fce8448a1ab", "source_sha256": "1a6f547024d44aa1c6ef7cfac921644043b72e7b828735a3abcdb0a2832faa79", "target_language": "python"}
# text.css — portiert nach python
# Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat/text.css
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

from __future__ import annotations

import argparse
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class Declaration:
    property: str
    value: str


@dataclass(frozen=True)
class Comment:
    lines: tuple[str, ...]


@dataclass(frozen=True)
class Rule:
    selector: str
    declarations: tuple[Declaration, ...]


@dataclass(frozen=True)
class Media:
    condition: str
    rules: tuple[Rule, ...]


Node = Comment | Rule | Media


def declarations(*pairs: tuple[str, str]) -> tuple[Declaration, ...]:
    return tuple(Declaration(property, value) for property, value in pairs)


def render(node: Node, indent: int = 0) -> str:
    prefix = " " * indent

    if isinstance(node, Comment):
        return "\n".join(prefix + line for line in node.lines)

    if isinstance(node, Rule):
        lines = [f"{prefix}{node.selector} {{"]
        lines.extend(
            f"{prefix}  {declaration.property}: {declaration.value};"
            for declaration in node.declarations
        )
        lines.append(f"{prefix}}}")
        return "\n".join(lines)

    lines = [f"{prefix}@media {node.condition} {{"]
    lines.append(
        "\n\n".join(render(rule, indent + 2) for rule in node.rules)
    )
    lines.append(f"{prefix}}}")
    return "\n".join(lines)


DOCUMENT: tuple[Node, ...] = (
    Comment((
        "/* =============================================",
        "   CHAT TEXT STYLING",
        "   ============================================= */",
    )),
    Rule(
        ".chat-thinking",
        declarations(
            ("margin-bottom", "10px"),
            ("padding", "10px 12px"),
            ("border-radius", "var(--radius-md)"),
            ("border", "1px dashed rgba(255, 255, 255, 0.18)"),
            ("background", "rgba(255, 255, 255, 0.04)"),
            ("color", "var(--muted)"),
            ("font-size", "12px"),
            ("line-height", "1.4"),
        ),
    ),
    Rule(
        ':root[data-theme-mode="light"] .chat-thinking',
        declarations(
            ("border-color", "rgba(16, 24, 40, 0.25)"),
            ("background", "rgba(16, 24, 40, 0.04)"),
        ),
    ),
    Rule(
        ".chat-text",
        declarations(
            ("font-size", "14px"),
            ("line-height", "1.5"),
            ("word-wrap", "break-word"),
            ("overflow-wrap", "break-word"),
        ),
    ),
    Rule(
        ".chat-text :where(p, ul, ol, pre, blockquote, table)",
        declarations(("margin", "0")),
    ),
    Rule(
        ".chat-text :where(p + p, p + ul, p + ol, p + pre, p + blockquote)",
        declarations(("margin-top", "0.75em")),
    ),
    Rule(
        ".chat-text :where(ul, ol)",
        declarations(("padding-left", "1.5em")),
    ),
    Rule(
        ".chat-text :where(li + li)",
        declarations(("margin-top", "0.25em")),
    ),
    Rule(
        ".chat-text :where(a)",
        declarations(
            ("color", "var(--accent)"),
            ("text-decoration", "underline"),
            ("text-underline-offset", "2px"),
        ),
    ),
    Rule(
        ".chat-text :where(a:hover)",
        declarations(("opacity", "0.8")),
    ),
    Rule(
        ".chat-text :where(code)",
        declarations(
            ("font-family", "var(--mono)"),
            ("font-size", "0.9em"),
        ),
    ),
    Rule(
        ".chat-text :where(.markdown-inline-image)",
        declarations(
            ("display", "block"),
            ("max-width", "min(100%, 420px)"),
            ("max-height", "320px"),
            ("width", "auto"),
            ("height", "auto"),
            ("margin-top", "0.75em"),
            ("border", "1px solid var(--border)"),
            ("border-radius", "var(--radius-md)"),
            ("background", "color-mix(in srgb, var(--secondary) 70%, transparent)"),
            ("object-fit", "contain"),
        ),
    ),
    Rule(
        ".chat-text :where(:not(pre) > code)",
        declarations(
            ("background", "rgba(0, 0, 0, 0.15)"),
            ("padding", "0.15em 0.4em"),
            ("border-radius", "var(--radius-sm)"),
            ("overflow-wrap", "normal"),
            ("word-break", "keep-all"),
        ),
    ),
    Rule(
        ".chat-text :where(pre)",
        declarations(
            ("background", "rgba(0, 0, 0, 0.15)"),
            ("border-radius", "var(--radius-sm)"),
            ("padding", "10px 12px"),
            ("overflow-x", "auto"),
        ),
    ),
    Rule(
        ".chat-text :where(pre code)",
        declarations(
            ("background", "none"),
            ("padding", "0"),
        ),
    ),
    Rule(
        ".chat-text :where(blockquote)",
        declarations(
            ("border-left", "3px solid var(--border-strong)"),
            ("padding-left", "12px"),
            ("margin-left", "0"),
            ("color", "var(--muted)"),
            ("background", "rgba(255, 255, 255, 0.02)"),
            ("padding", "8px 12px"),
            ("border-radius", "0 var(--radius-sm) var(--radius-sm) 0"),
        ),
    ),
    Rule(
        ".chat-text :where(blockquote blockquote)",
        declarations(
            ("margin-top", "8px"),
            ("border-left-color", "var(--border-hover)"),
            ("background", "rgba(255, 255, 255, 0.03)"),
        ),
    ),
    Rule(
        ".chat-text :where(blockquote blockquote blockquote)",
        declarations(
            ("border-left-color", "var(--muted-strong)"),
            ("background", "rgba(255, 255, 255, 0.04)"),
        ),
    ),
    Rule(
        ':root[data-theme-mode="light"] .chat-text :where(blockquote)',
        declarations(("background", "rgba(0, 0, 0, 0.03)")),
    ),
    Rule(
        ':root[data-theme-mode="light"] .chat-text :where(blockquote blockquote)',
        declarations(("background", "rgba(0, 0, 0, 0.05)")),
    ),
    Rule(
        ':root[data-theme-mode="light"] .chat-text :where(blockquote blockquote blockquote)',
        declarations(("background", "rgba(0, 0, 0, 0.04)")),
    ),
    Rule(
        ':root[data-theme-mode="light"] .chat-text :where(:not(pre) > code)',
        declarations(
            ("background", "rgba(0, 0, 0, 0.08)"),
            ("border", "1px solid rgba(0, 0, 0, 0.1)"),
        ),
    ),
    Rule(
        ':root[data-theme-mode="light"] .chat-text :where(pre)',
        declarations(
            ("background", "rgba(0, 0, 0, 0.05)"),
            ("border", "1px solid rgba(0, 0, 0, 0.1)"),
        ),
    ),
    Rule(
        ".chat-text :where(hr)",
        declarations(
            ("border", "none"),
            ("border-top", "1px solid var(--border)"),
            ("margin", "1em 0"),
        ),
    ),
    Comment((
        "/* =============================================",
        "   RTL (Right-to-Left) SUPPORT",
        "   ============================================= */",
    )),
    Rule(
        '.chat-text[dir="rtl"]',
        declarations(("text-align", "right")),
    ),
    Rule(
        '.chat-text[dir="rtl"] :where(ul, ol)',
        declarations(
            ("padding-left", "0"),
            ("padding-right", "1.5em"),
        ),
    ),
    Rule(
        '.chat-text[dir="rtl"] :where(blockquote)',
        declarations(
            ("border-left", "none"),
            ("border-right", "3px solid var(--border)"),
            ("padding-left", "0"),
            ("padding-right", "1em"),
        ),
    ),
    Media(
        "(max-width: 640px)",
        (
            Rule(
                ".chat-text :where(pre)",
                declarations(
                    ("padding", "8px 10px"),
                    ("font-size", "12px"),
                    ("border-radius", "var(--radius-sm)"),
                ),
            ),
            Rule(
                ".chat-text :where(.markdown-inline-image)",
                declarations(
                    ("max-width", "100%"),
                    ("max-height", "240px"),
                ),
            ),
            Rule(
                ".chat-text :where(blockquote)",
                declarations(("padding", "6px 10px")),
            ),
        ),
    ),
)


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Generiert das CSS-Dokument und schreibt es in eine Datei."
    )
    parser.add_argument("datei", type=Path, help="Zieldatei für das CSS")
    args = parser.parse_args()

    css = "\n\n".join(render(node) for node in DOCUMENT) + "\n"
    args.datei.write_text(css, encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
