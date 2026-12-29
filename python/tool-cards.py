#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "a3962eafa00d3540548c392abe20a46101c71f978149e5ed42da45fa6026c914", "source_sha256": "aa01e8327992827e83740a4c05a53f0f110f8e92d07c9e798c59faf79474d45a", "target_language": "python"}
# tool-cards.css — portiert nach python
# Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat/tool-cards.css
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

from __future__ import annotations

import argparse
from dataclasses import dataclass
from pathlib import Path
from typing import TypeAlias


@dataclass(frozen=True)
class Comment:
    text: str


@dataclass(frozen=True)
class Rule:
    selector: str
    declarations: tuple[tuple[str, str], ...]


@dataclass(frozen=True)
class Group:
    header: str
    children: tuple["Node", ...]


Node: TypeAlias = Comment | Rule | Group


def rule(selector: str, *declarations: tuple[str, str]) -> Rule:
    return Rule(selector, declarations)


def comment(text: str) -> Comment:
    return Comment(text)


def group(header: str, *children: Node) -> Group:
    return Group(header, children)


DOCUMENT: tuple[Node, ...] = (
    comment("Tool Card Styles"),
    rule(
        ".chat-tool-card",
        ("border", "1px solid color-mix(in srgb, var(--border) 85%, transparent)"),
        ("border-radius", "var(--radius-md)"),
        ("padding", "12px 14px"),
        ("margin-top", "6px"),
        ("background", "color-mix(in srgb, var(--card) 88%, var(--secondary) 12%)"),
        ("box-shadow", "inset 0 1px 0 color-mix(in srgb, var(--bg) 75%, transparent)"),
        (
            "transition",
            "border-color var(--duration-fast) ease-out,\n"
            "background var(--duration-fast) ease-out,\n"
            "box-shadow var(--duration-fast) ease-out",
        ),
        ("max-height", "120px"),
        ("overflow", "hidden"),
    ),
    rule(
        ".chat-tool-card--expanded",
        ("max-height", "none"),
        ("overflow", "visible"),
    ),
    rule(
        ".chat-tool-card:hover",
        ("border-color", "color-mix(in srgb, var(--border-strong) 80%, transparent)"),
        ("background", "color-mix(in srgb, var(--card) 70%, var(--bg-hover) 30%)"),
        ("box-shadow", "inset 0 1px 0 color-mix(in srgb, var(--bg) 85%, transparent)"),
    ),
    comment("First tool card in a group - no top margin"),
    rule(".chat-tool-card:first-child", ("margin-top", "0")),
    rule(".chat-tool-card--clickable", ("cursor", "pointer")),
    rule(
        ".chat-tool-card--clickable:focus",
        ("outline", "2px solid var(--accent)"),
        ("outline-offset", "2px"),
    ),
    comment("Header with title and chevron"),
    rule(
        ".chat-tool-card__header",
        ("display", "flex"),
        ("justify-content", "space-between"),
        ("align-items", "flex-start"),
        ("gap", "10px"),
    ),
    rule(
        ".chat-tool-card__actions",
        ("display", "inline-flex"),
        ("align-items", "center"),
        ("gap", "6px"),
        ("flex-wrap", "wrap"),
        ("justify-content", "flex-end"),
    ),
    rule(
        ".chat-tool-card__title",
        ("display", "inline-flex"),
        ("align-items", "center"),
        ("gap", "6px"),
        ("font-weight", "600"),
        ("font-size", "14px"),
        ("line-height", "1.2"),
    ),
    rule(
        ".chat-tool-card__icon",
        ("display", "inline-flex"),
        ("align-items", "center"),
        ("justify-content", "center"),
        ("width", "16px"),
        ("height", "16px"),
        ("flex-shrink", "0"),
    ),
    rule(
        ".chat-tool-card__icon svg",
        ("width", "14px"),
        ("height", "14px"),
        ("stroke", "currentColor"),
        ("fill", "none"),
        ("stroke-width", "1.5px"),
        ("stroke-linecap", "round"),
        ("stroke-linejoin", "round"),
    ),
    comment('"View >" action link'),
    rule(
        ".chat-tool-card__action,\n.chat-tool-card__action-btn",
        ("display", "inline-flex"),
        ("align-items", "center"),
        ("justify-content", "center"),
        ("gap", "4px"),
        ("font-size", "11px"),
        ("color", "var(--muted)"),
        ("opacity", "1"),
        (
            "transition",
            "color 150ms ease-out,\n"
            "background 150ms ease-out,\n"
            "border-color 150ms ease-out",
        ),
    ),
    rule(
        ".chat-tool-card__action-btn",
        ("width", "28px"),
        ("height", "28px"),
        ("padding", "0"),
        ("border", "1px solid color-mix(in srgb, var(--border) 80%, transparent)"),
        ("border-radius", "999px"),
        ("background", "color-mix(in srgb, var(--secondary) 55%, transparent)"),
        ("cursor", "pointer"),
        ("font", "inherit"),
    ),
    rule(
        ".chat-tool-card__action-icon",
        ("display", "inline-flex"),
        ("align-items", "center"),
        ("justify-content", "center"),
    ),
    rule(
        ".chat-tool-card__action-icon svg",
        ("width", "11px"),
        ("height", "11px"),
        ("stroke", "currentColor"),
        ("fill", "none"),
        ("stroke-width", "1.5px"),
        ("stroke-linecap", "round"),
        ("stroke-linejoin", "round"),
    ),
    rule(
        ".chat-tool-card--clickable:hover .chat-tool-card__action,\n"
        ".chat-tool-card__action-btn:hover,\n"
        ".chat-tool-card__action-btn:focus-visible",
        ("color", "var(--text)"),
        ("background", "color-mix(in srgb, var(--bg-hover) 70%, transparent)"),
        ("border-color", "color-mix(in srgb, var(--border-strong) 70%, transparent)"),
    ),
    comment("Status indicator for completed/empty results"),
    rule(
        ".chat-tool-card__status",
        ("display", "inline-flex"),
        ("align-items", "center"),
        ("color", "var(--ok)"),
    ),
    rule(
        ".chat-tool-card__status svg",
        ("width", "14px"),
        ("height", "14px"),
        ("stroke", "currentColor"),
        ("fill", "none"),
        ("stroke-width", "2px"),
        ("stroke-linecap", "round"),
        ("stroke-linejoin", "round"),
    ),
    rule(
        ".chat-tool-card__status-text",
        ("font-size", "11px"),
        ("margin-top", "10px"),
    ),
    rule(
        ".chat-tool-card__detail",
        ("font-size", "12px"),
        ("color", "var(--muted)"),
        ("margin-top", "6px"),
    ),
    comment("Collapsed preview - fixed height with truncation"),
    rule(
        ".chat-tools-inline",
        ("display", "grid"),
        ("gap", "6px"),
    ),
    rule(".chat-tool-card__block", ("margin-top", "12px")),
    rule(
        ".chat-tool-card__preview,\n.chat-tool-card__raw",
        ("margin-top", "12px"),
    ),
    rule(
        ".chat-tool-card__preview",
        ("border", "1px solid color-mix(in srgb, var(--border) 78%, transparent)"),
        ("border-radius", "var(--radius-md)"),
        ("background", "color-mix(in srgb, var(--secondary) 78%, transparent)"),
        ("overflow", "hidden"),
    ),
    rule(
        ".chat-tool-card__preview-header",
        ("display", "flex"),
        ("align-items", "center"),
        ("justify-content", "space-between"),
        ("gap", "10px"),
        ("padding", "10px 12px"),
        ("border-bottom", "1px solid color-mix(in srgb, var(--border) 72%, transparent)"),
        ("background", "color-mix(in srgb, var(--card) 82%, transparent)"),
    ),
    rule(
        ".chat-tool-card__preview-label",
        ("font-size", "11px"),
        ("font-weight", "600"),
        ("letter-spacing", "0.04em"),
        ("text-transform", "uppercase"),
        ("color", "var(--muted)"),
    ),
    rule(
        ".chat-tool-card__preview-tabs",
        ("display", "inline-flex"),
        ("align-items", "center"),
        ("gap", "4px"),
    ),
    rule(
        ".chat-tool-card__preview-tab",
        ("border", "1px solid color-mix(in srgb, var(--border) 76%, transparent)"),
        ("background", "color-mix(in srgb, var(--bg) 72%, transparent)"),
        ("color", "var(--muted)"),
        ("border-radius", "999px"),
        ("padding", "4px 10px"),
        ("font", "inherit"),
        ("font-size", "12px"),
        ("cursor", "pointer"),
        (
            "transition",
            "color 150ms ease-out,\n"
            "border-color 150ms ease-out,\n"
            "background 150ms ease-out",
        ),
    ),
    rule(
        ".chat-tool-card__preview-tab.is-active,\n"
        ".chat-tool-card__preview-tab:hover,\n"
        ".chat-tool-card__preview-tab:focus-visible",
        ("color", "var(--text)"),
        ("border-color", "color-mix(in srgb, var(--border-strong) 80%, transparent)"),
        ("background", "color-mix(in srgb, var(--card) 92%, transparent)"),
    ),
    rule(".chat-tool-card__preview-panel", ("padding", "12px")),
    rule(
        ".chat-tool-card__preview-frame",
        ("display", "block"),
        ("width", "100%"),
        ("min-height", "420px"),
        ("border", "1px solid color-mix(in srgb, var(--border) 68%, transparent)"),
        ("border-radius", "var(--radius-md)"),
        ("background", "#fff"),
    ),
    rule(
        ".chat-tool-card__raw-toggle",
        ("width", "100%"),
        ("display", "inline-flex"),
        ("align-items", "center"),
        ("justify-content", "space-between"),
        ("gap", "8px"),
        ("padding", "10px 12px"),
        ("border", "1px solid color-mix(in srgb, var(--border) 75%, transparent)"),
        ("border-radius", "var(--radius-md)"),
        ("background", "color-mix(in srgb, var(--secondary) 68%, transparent)"),
        ("color", "var(--muted)"),
        ("font", "inherit"),
        ("font-size", "12px"),
        ("cursor", "pointer"),
        (
            "transition",
            "color 150ms ease-out,\n"
            "border-color 150ms ease-out,\n"
            "background 150ms ease-out",
        ),
    ),
    rule(
        ".chat-tool-card__raw-toggle:hover,\n.chat-tool-card__raw-toggle:focus-visible",
        ("color", "var(--text)"),
        ("border-color", "color-mix(in srgb, var(--border-strong) 80%, transparent)"),
        ("background", "color-mix(in srgb, var(--card) 92%, transparent)"),
    ),
    rule(
        '.chat-tool-card__raw-toggle[aria-expanded="true"] '
        ".chat-tool-card__raw-toggle-icon",
        ("transform", "rotate(180deg)"),
    ),
    rule(
        ".chat-tool-card__raw-toggle-icon",
        ("display", "inline-flex"),
        ("align-items", "center"),
        ("justify-content", "center"),
        ("transition", "transform 150ms ease-out"),
    ),
    rule(
        ".chat-tool-card__raw-toggle-icon svg",
        ("width", "14px"),
        ("height", "14px"),
        ("stroke", "currentColor"),
        ("fill", "none"),
        ("stroke-width", "1.6px"),
        ("stroke-linecap", "round"),
        ("stroke-linejoin", "round"),
    ),
    rule(".chat-tool-card__raw-body", ("margin-top", "8px")),
    rule(
        ".chat-tool-card__block-header",
        ("display", "inline-flex"),
        ("align-items", "center"),
        ("gap", "6px"),
        ("margin-bottom", "6px"),
        ("color", "var(--muted)"),
    ),
    rule(
        ".chat-tool-card__block-icon",
        ("display", "inline-flex"),
        ("align-items", "center"),
        ("justify-content", "center"),
        ("width", "14px"),
        ("height", "14px"),
    ),
    rule(
        ".chat-tool-card__block-icon svg",
        ("width", "14px"),
        ("height", "14px"),
        ("stroke", "currentColor"),
        ("fill", "none"),
        ("stroke-width", "1.5px"),
        ("stroke-linecap", "round"),
        ("stroke-linejoin", "round"),
    ),
    rule(
        ".chat-tool-card__block-label",
        ("font-size", "11px"),
        ("font-weight", "600"),
        ("letter-spacing", "0.04em"),
        ("text-transform", "uppercase"),
        ("color", "inherit"),
    ),
    rule(
        ".chat-tool-card__block-preview,\n"
        ".chat-tool-card__block-content,\n"
        ".chat-tool-card__block-empty",
        ("margin", "0"),
        ("padding", "11px 12px"),
        ("border-radius", "var(--radius-md)"),
        ("border", "1px solid color-mix(in srgb, var(--border) 75%, transparent)"),
        ("background", "color-mix(in srgb, var(--secondary) 82%, transparent)"),
        ("font-size", "11px"),
        ("line-height", "1.45"),
        ("white-space", "pre-wrap"),
        ("word-break", "break-word"),
    ),
    rule(
        ".chat-tool-card__block-preview,\n.chat-tool-card__block-empty",
        ("color", "var(--muted)"),
    ),
    rule(
        ".chat-tool-card__block-content",
        ("color", "var(--text)"),
        ("overflow-x", "auto"),
    ),
    rule(
        ".chat-tool-card__block-preview",
        ("overflow", "hidden"),
        ("max-height", "52px"),
    ),
    rule(
        ".chat-tools-summary",
        ("display", "flex"),
        ("align-items", "center"),
        ("gap", "6px"),
        ("padding", "8px 12px"),
        ("cursor", "pointer"),
        ("font-size", "12px"),
        ("font-weight", "500"),
        ("color", "var(--muted)"),
        ("user-select", "none"),
        ("list-style", "none"),
        (
            "transition",
            "color 150ms ease,\nbackground 150ms ease",
        ),
    ),
    rule(".chat-tools-summary::-webkit-details-marker", ("display", "none")),
    rule(
        ".chat-tools-summary::before",
        ("content", '"▸"'),
        ("font-size", "10px"),
        ("flex-shrink", "0"),
        ("transition", "transform 150ms ease"),
    ),
    rule(
        ".chat-tools-collapse[open] > .chat-tools-summary::before",
        ("transform", "rotate(90deg)"),
    ),
    rule(
        ".chat-tools-summary:hover",
        ("color", "var(--text)"),
        ("background", "color-mix(in srgb, var(--bg-hover) 50%, transparent)"),
    ),
    rule(
        ".chat-tools-summary__icon",
        ("display", "inline-flex"),
        ("align-items", "center"),
        ("width", "14px"),
        ("height", "14px"),
        ("color", "var(--accent)"),
        ("opacity", "0.7"),
        ("flex-shrink", "0"),
    ),
    rule(
        ".chat-tools-summary__icon svg",
        ("width", "14px"),
        ("height", "14px"),
        ("stroke", "currentColor"),
        ("fill", "none"),
        ("stroke-width", "1.5px"),
        ("stroke-linecap", "round"),
        ("stroke-linejoin", "round"),
    ),
    rule(
        ".chat-tools-summary__count",
        ("font-weight", "600"),
        ("color", "var(--text)"),
    ),
    rule(
        ".chat-tools-summary__names",
        ("color", "var(--muted)"),
        ("font-weight", "400"),
        ("overflow", "hidden"),
        ("text-overflow", "ellipsis"),
        ("white-space", "nowrap"),
    ),
    rule(
        ".chat-tools-collapse__body",
        ("padding", "4px 12px 12px"),
        ("border-top", "1px solid color-mix(in srgb, var(--border) 60%, transparent)"),
    ),
    rule(
        ".chat-tools-collapse__body .chat-tool-card:first-child",
        ("margin-top", "8px"),
    ),
    rule(
        ".chat-json-collapse",
        ("margin-top", "4px"),
        ("border", "1px solid color-mix(in srgb, var(--border) 80%, transparent)"),
        ("border-radius", "var(--radius-md)"),
        ("background", "color-mix(in srgb, var(--secondary) 60%, transparent)"),
        ("overflow", "hidden"),
    ),
    rule(
        ".chat-json-summary",
        ("display", "flex"),
        ("align-items", "center"),
        ("gap", "6px"),
        ("padding", "6px 10px"),
        ("cursor", "pointer"),
        ("font-size", "12px"),
        ("color", "var(--muted)"),
        ("user-select", "none"),
        ("list-style", "none"),
        (
            "transition",
            "color 150ms ease,\nbackground 150ms ease",
        ),
    ),
    rule(".chat-json-summary::-webkit-details-marker", ("display", "none")),
    rule(
        ".chat-json-summary::before",
        ("content", '"▸"'),
        ("font-size", "10px"),
        ("flex-shrink", "0"),
        ("transition", "transform 150ms ease"),
    ),
    rule(
        ".chat-json-collapse[open] > .chat-json-summary::before",
        ("transform", "rotate(90deg)"),
    ),
    rule(
        ".chat-json-summary:hover",
        ("color", "var(--text)"),
        ("background", "color-mix(in srgb, var(--bg-hover) 50%, transparent)"),
    ),
    rule(
        ".chat-json-badge",
        ("display", "inline-flex"),
        ("align-items", "center"),
        ("padding", "1px 5px"),
        ("border-radius", "var(--radius-sm)"),
        ("background", "color-mix(in srgb, var(--accent) 15%, transparent)"),
        ("color", "var(--accent)"),
        ("font-size", "10px"),
        ("font-weight", "600"),
        ("text-transform", "uppercase"),
        ("letter-spacing", "0.04em"),
        ("line-height", "1.4"),
        ("flex-shrink", "0"),
    ),
    rule(
        ".chat-json-label",
        ("font-family", "var(--mono)"),
        ("font-size", "11px"),
        ("overflow", "hidden"),
        ("text-overflow", "ellipsis"),
        ("white-space", "nowrap"),
    ),
    rule(
        ".chat-json-content",
        ("margin", "0"),
        ("padding", "10px 12px"),
        ("border-top", "1px solid color-mix(in srgb, var(--border) 60%, transparent)"),
        ("font-family", "var(--mono)"),
        ("font-size", "12px"),
        ("line-height", "1.5"),
        ("color", "var(--text)"),
        ("overflow-x", "auto"),
        ("max-height", "400px"),
        ("overflow-y", "auto"),
    ),
    rule(
        ".chat-json-content code",
        ("font-family", "inherit"),
        ("font-size", "inherit"),
    ),
    rule(".chat-tool-msg-collapse", ("margin-top", "2px")),
    rule(
        ".chat-tool-msg-summary",
        ("display", "flex"),
        ("align-items", "center"),
        ("gap", "6px"),
        ("padding", "6px 10px"),
        ("cursor", "pointer"),
        ("font-size", "12px"),
        ("color", "var(--muted)"),
        ("user-select", "none"),
        ("list-style", "none"),
        ("border", "1px solid color-mix(in srgb, var(--border) 75%, transparent)"),
        ("border-radius", "var(--radius-md)"),
        ("background", "color-mix(in srgb, var(--bg-hover) 35%, transparent)"),
        ("width", "100%"),
        ("text-align", "left"),
        ("appearance", "none"),
        ("-webkit-appearance", "none"),
        ("font", "inherit"),
        (
            "transition",
            "color 150ms ease,\n"
            "background 150ms ease,\n"
            "border-color 150ms ease",
        ),
    ),
    rule(
        '.chat-tool-msg-summary[type="button"]',
        ("background", "color-mix(in srgb, var(--bg-hover) 35%, transparent)"),
    ),
    rule(
        ".chat-tool-msg-summary::-webkit-details-marker",
        ("display", "none"),
    ),
    rule(
        ".chat-tool-msg-summary::before",
        ("content", '"▸"'),
        ("font-size", "10px"),
        ("flex-shrink", "0"),
        ("transition", "transform 150ms ease"),
    ),
    rule(
        ".chat-tool-msg-collapse--static > .chat-tool-msg-summary::before",
        ("display", "none"),
    ),
    rule(
        ".chat-tool-msg-collapse--manual.is-open > .chat-tool-msg-summary::before,\n"
        '.chat-tool-msg-summary[aria-expanded="true"]::before',
        ("transform", "rotate(90deg)"),
    ),
    rule(
        ".chat-tool-msg-collapse[open] > .chat-tool-msg-summary::before",
        ("transform", "rotate(90deg)"),
    ),
    rule(
        ".chat-tool-msg-summary:hover",
        ("color", "var(--text)"),
        ("background", "color-mix(in srgb, var(--bg-hover) 60%, transparent)"),
        ("border-color", "color-mix(in srgb, var(--border-strong) 70%, transparent)"),
    ),
    rule(
        ".chat-tool-msg-summary__icon",
        ("display", "inline-flex"),
        ("align-items", "center"),
        ("justify-content", "center"),
        ("width", "14px"),
        ("height", "14px"),
        ("color", "var(--accent)"),
        ("opacity", "0.75"),
        ("flex-shrink", "0"),
    ),
    rule(
        ".chat-tool-msg-summary__icon svg",
        ("width", "14px"),
        ("height", "14px"),
        ("stroke", "currentColor"),
        ("fill", "none"),
        ("stroke-width", "1.5px"),
        ("stroke-linecap", "round"),
        ("stroke-linejoin", "round"),
    ),
    rule(
        ".chat-tool-msg-summary__label",
        ("font-weight", "600"),
        ("color", "var(--text)"),
        ("flex-shrink", "0"),
    ),
    rule(
        ".chat-tool-msg-summary__names",
        ("font-family", "var(--mono)"),
        ("font-size", "11px"),
        ("opacity", "0.85"),
        ("flex", "1 1 0"),
        ("overflow", "hidden"),
        ("text-overflow", "ellipsis"),
        ("white-space", "nowrap"),
        ("min-width", "0"),
    ),
    rule(
        ".chat-tool-msg-summary__preview",
        ("font-family", "var(--mono)"),
        ("font-size", "11px"),
        ("opacity", "0.85"),
        ("flex", "1 1 0"),
        ("overflow", "hidden"),
        ("text-overflow", "ellipsis"),
        ("white-space", "nowrap"),
        ("min-width", "0"),
    ),
    rule(
        ".chat-tool-msg-summary__spacer",
        ("flex", "1 1 auto"),
    ),
    rule(
        ".chat-tool-msg-summary__btn",
        ("width", "24px"),
        ("height", "24px"),
        ("padding", "0"),
        ("border", "1px solid color-mix(in srgb, var(--border) 70%, transparent)"),
        ("border-radius", "999px"),
        ("background", "color-mix(in srgb, var(--secondary) 55%, transparent)"),
        ("color", "var(--muted)"),
        ("display", "inline-flex"),
        ("align-items", "center"),
        ("justify-content", "center"),
        ("cursor", "pointer"),
        ("flex-shrink", "0"),
    ),
    rule(
        ".chat-tool-msg-summary__btn:hover,\n"
        ".chat-tool-msg-summary__btn:focus-visible",
        ("color", "var(--text)"),
        ("background", "color-mix(in srgb, var(--bg-hover) 70%, transparent)"),
        ("border-color", "color-mix(in srgb, var(--border-strong) 70%, transparent)"),
    ),
    rule(
        ".chat-tool-msg-summary__btn svg",
        ("width", "11px"),
        ("height", "11px"),
        ("stroke", "currentColor"),
        ("fill", "none"),
        ("stroke-width", "1.5px"),
        ("stroke-linecap", "round"),
        ("stroke-linejoin", "round"),
    ),
    rule(".chat-tool-msg-body", ("padding-top", "8px")),
    comment("Reading Indicator"),
    rule(
        ".chat-reading-indicator",
        ("background", "transparent"),
        ("border", "1px solid var(--border)"),
        ("padding", "12px"),
        ("display", "inline-flex"),
    ),
    rule(
        ".chat-reading-indicator__dots",
        ("display", "flex"),
        ("gap", "6px"),
        ("align-items", "center"),
    ),
    rule(
        ".chat-reading-indicator__dots span",
        ("width", "6px"),
        ("height", "6px"),
        ("border-radius", "50%"),
        ("background", "var(--muted)"),
        ("animation", "reading-pulse 1.4s ease-in-out infinite"),
    ),
    rule(
        ".chat-reading-indicator__dots span:nth-child(1)",
        ("animation-delay", "0s"),
    ),
    rule(
        ".chat-reading-indicator__dots span:nth-child(2)",
        ("animation-delay", "0.2s"),
    ),
    rule(
        ".chat-reading-indicator__dots span:nth-child(3)",
        ("animation-delay", "0.4s"),
    ),
    group(
        "@keyframes reading-pulse",
        rule(
            "0%,\n60%,\n100%",
            ("opacity", "0.3"),
            ("transform", "scale(0.8)"),
        ),
        rule(
            "30%",
            ("opacity", "1"),
            ("transform", "scale(1)"),
        ),
    ),
    group(
        "@media (max-width: 768px)",
        rule(
            ".chat-tool-card",
            ("padding", "8px 10px"),
            ("max-height", "100px"),
        ),
        rule(".chat-tool-card__title", ("font-size", "12px")),
        rule(
            ".chat-tool-card__preview",
            ("padding", "6px 8px"),
            ("margin-top", "6px"),
            ("font-size", "10px"),
            ("max-height", "36px"),
        ),
        rule(".chat-tool-card__detail", ("font-size", "11px")),
        rule(".chat-tools-summary", ("padding", "6px 10px")),
        rule(
            ".chat-tools-collapse__body",
            ("padding", "4px 10px 10px"),
        ),
        rule(
            ".chat-json-content",
            ("padding", "8px 10px"),
            ("font-size", "11px"),
            ("max-height", "300px"),
        ),
    ),
    group(
        "@media (max-width: 480px)",
        rule(
            ".chat-tool-card",
            ("padding", "6px 8px"),
            ("max-height", "80px"),
        ),
        rule(
            ".chat-tool-card__preview",
            ("padding", "4px 6px"),
            ("max-height", "28px"),
        ),
        rule(".chat-json-content", ("max-height", "200px")),
    ),
)


def render(nodes: tuple[Node, ...], depth: int = 0) -> str:
    indentation = "  " * depth
    output: list[str] = []

    for node in nodes:
        if isinstance(node, Comment):
            output.append(f"{indentation}/* {node.text} */\n")
        elif isinstance(node, Rule):
            output.append(f"{indentation}{node.selector} {{\n")
            for name, value in node.declarations:
                lines = value.splitlines()
                output.append(f"{indentation}  {name}: {lines[0]}")
                if len(lines) == 1:
                    output.append(";\n")
                else:
                    output.append(",\n")
                    for index, line in enumerate(lines[1:]):
                        suffix = ";" if index == len(lines) - 2 else ","
                        output.append(f"{indentation}    {line}{suffix}\n")
            output.append(f"{indentation}}}\n")
        else:
            output.append(f"{indentation}{node.header} {{\n")
            output.append(render(node.children, depth + 1))
            output.append(f"{indentation}}}\n")

    return "".join(output)


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Erzeugt die CSS-Datei tool-cards.css."
    )
    parser.add_argument(
        "output",
        type=Path,
        help="Pfad zur Ausgabedatei",
    )
    args = parser.parse_args()
    args.output.write_text(render(DOCUMENT), encoding="utf-8")


if __name__ == "__main__":
    main()
