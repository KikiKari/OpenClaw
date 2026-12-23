#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "a8640aa1fd80e94b3585db0ecc10d62eaa7f3d82a1a0a96b7c3aac19ac188ef7", "source_sha256": "c8146438182107f57b481d4784efc2cba13328547606f19be59622815ceec21d", "target_language": "python"}
# TikTok-Live-Viewer.css — portiert nach python
# Quelle: css, Projects@abstractions:css/TikTok-Live-Viewer.css
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
"""
Generiert die TikTok-Live-Viewer.css strukturiert und schreibt sie in eine Datei.
"""

from __future__ import annotations
import argparse
import sys
from dataclasses import dataclass, field
from typing import List, Optional, Union


@dataclass
class Property:
    name: str
    value: str

    def css(self, indent: str = "") -> str:
        return f"{indent}{self.name}: {self.value};"


@dataclass
class Rule:
    selector: str
    properties: List[Property] = field(default_factory=list)
    children: List["Rule"] = field(default_factory=list)

    def add_prop(self, name: str, value: str) -> "Rule":
        self.properties.append(Property(name, value))
        return self

    def add_child(self, child: "Rule") -> "Rule":
        self.children.append(child)
        return self

    def css(self, indent: str = "") -> str:
        lines = []
        if self.properties:
            lines.append(f"{indent}{self.selector} {{")
            for prop in self.properties:
                lines.append(prop.css(indent + "  "))
            lines.append(f"{indent}}}")
        for child in self.children:
            lines.append(child.css(indent))
        return "\n".join(lines)


@dataclass
class AtRule:
    name: str
    params: str
    rules: List[Rule] = field(default_factory=list)

    def add_rule(self, rule: Rule) -> "AtRule":
        self.rules.append(rule)
        return self

    def css(self, indent: str = "") -> str:
        lines = [f"{indent}@{self.name} {self.params} {{"]
        for rule in self.rules:
            lines.append(rule.css(indent + "  "))
        lines.append(f"{indent}}}")
        return "\n".join(lines)


@dataclass
class KeyframesRule:
    name: str
    keyframes: List[Rule] = field(default_factory=list)

    def add_keyframe(self, selector: str, properties: List[Property]) -> "KeyframesRule":
        self.keyframes.append(Rule(selector, properties))
        return self

    def css(self, indent: str = "") -> str:
        lines = [f"{indent}@keyframes {self.name} {{"]
        for kf in self.keyframes:
            lines.append(kf.css(indent + "  "))
        lines.append(f"{indent}}}")
        return "\n".join(lines)


@dataclass
class Stylesheet:
    rules: List[Union[Rule, AtRule, KeyframesRule]] = field(default_factory=list)

    def add(self, item: Union[Rule, AtRule, KeyframesRule]) -> "Stylesheet":
        self.rules.append(item)
        return self

    def css(self) -> str:
        return "\n\n".join(rule.css() for rule in self.rules)


def build_stylesheet() -> Stylesheet:
    ss = Stylesheet()

    # :root
    root = Rule(":root")
    root.add_prop("--bg", "#0f1115")
    root.add_prop("--card", "#171a21")
    root.add_prop("--line", "#262b36")
    root.add_prop("--text", "#f2f4f8")
    root.add_prop("--muted", "#9aa3b2")
    root.add_prop("--tt", "#fe2c55")
    root.add_prop("--ok", "#22c55e")
    root.add_prop("--warn", "#f59e0b")
    root.add_prop("color-scheme", "dark")
    ss.add(root)

    # @media (prefers-color-scheme: light)
    light_media = AtRule("media", "(prefers-color-scheme: light)")
    light_root = Rule(":root")
    light_root.add_prop("--bg", "#f6f7f9")
    light_root.add_prop("--card", "#fff")
    light_root.add_prop("--line", "#e3e6ea")
    light_root.add_prop("--text", "#16191d")
    light_root.add_prop("--muted", "#6b7280")
    light_media.add_rule(light_root)
    ss.add(light_media)

    # *
    star = Rule("*")
    star.add_prop("box-sizing", "border-box")
    ss.add(star)

    # body
    body = Rule("body")
    body.add_prop("margin", "0")
    body.add_prop("background", "var(--bg)")
    body.add_prop("color", "var(--text)")
    body.add_prop("font", '15px/1.5 -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif')
    ss.add(body)

    # .wrap
    wrap = Rule(".wrap")
    wrap.add_prop("max-width", "1180px")
    wrap.add_prop("margin", "0 auto")
    wrap.add_prop("padding", "16px")
    ss.add(wrap)

    # header
    header = Rule("header")
    header.add_prop("display", "flex")
    header.add_prop("gap", "12px")
    header.add_prop("align-items", "center")
    header.add_prop("flex-wrap", "wrap")
    header.add_prop("margin-bottom", "12px")
    ss.add(header)

    # h1
    h1 = Rule("h1")
    h1.add_prop("font-size", "17px")
    h1.add_prop("margin", "0")
    h1.add_prop("font-weight", "650")
    ss.add(h1)

    # .badge
    badge = Rule(".badge")
    badge.add_prop("display", "inline-flex")
    badge.add_prop("align-items", "center")
    badge.add_prop("gap", "6px")
    badge.add_prop("font-size", "11.5px")
    badge.add_prop("font-weight", "700")
    badge.add_prop("padding", "3px 10px")
    badge.add_prop("border-radius", "99px")
    badge.add_prop("background", "#2a2f3a")
    badge.add_prop("color", "var(--muted)")
    ss.add(badge)

    # .badge.live
    badge_live = Rule(".badge.live")
    badge_live.add_prop("background", "var(--tt)")
    badge_live.add_prop("color", "#fff")
    ss.add(badge_live)

    # .badge .dot
    badge_dot = Rule(".badge .dot")
    badge_dot.add_prop("width", "6px")
    badge_dot.add_prop("height", "6px")
    badge_dot.add_prop("border-radius", "50%")
    badge_dot.add_prop("background", "currentColor")
    ss.add(badge_dot)

    # .badge.live .dot
    badge_live_dot = Rule(".badge.live .dot")
    badge_live_dot.add_prop("animation", "pulse 1.6s infinite")
    ss.add(badge_live_dot)

    # @keyframes pulse
    pulse = KeyframesRule("pulse")
    pulse.add_keyframe("0%, 100%", [Property("opacity", "1")])
    pulse.add_keyframe("50%", [Property("opacity", ".25")])
    ss.add(pulse)

    # input, select, button
    input_select_button = Rule("input, select, button")
    input_select_button.add_prop("font", "inherit")
    input_select_button.add_prop("border-radius", "8px")
    input_select_button.add_prop("border", "1px solid var(--line)")
    input_select_button.add_prop("background", "var(--card)")
    input_select_button.add_prop("color", "var(--text)")
    input_select_button.add_prop("padding", "9px 12px")
    ss.add(input_select_button)

    # input
    input_rule = Rule("input")
    input_rule.add_prop("min-width", "220px")
    ss.add(input_rule)

    # button
    button = Rule("button")
    button.add_prop("cursor", "pointer")
    button.add_prop("font-weight", "600")
    ss.add(button)

    # button.primary
    button_primary = Rule("button.primary")
    button_primary.add_prop("background", "var(--tt)")
    button_primary.add_prop("border-color", "var(--tt)")
    button_primary.add_prop("color", "#fff")
    ss.add(button_primary)

    # .row
    row = Rule(".row")
    row.add_prop("display", "flex")
    row.add_prop("gap", "8px")
    row.add_prop("flex-wrap", "wrap")
    row.add_prop("align-items", "center")
    row.add_prop("margin-bottom", "10px")
    ss.add(row)

    # .grid
    grid = Rule(".grid")
    grid.add_prop("display", "grid")
    grid.add_prop("grid-template-columns", "minmax(0, 2fr) minmax(280px, 1fr)")
    grid.add_prop("gap", "14px")
    ss.add(grid)

    # @media (max-width: 900px)
    max_width_media = AtRule("media", "(max-width: 900px)")
    grid_mobile = Rule(".grid")
    grid_mobile.add_prop("grid-template-columns", "1fr")
    max_width_media.add_rule(grid_mobile)
    ss.add(max_width_media)

    # .card
    card = Rule(".card")
    card.add_prop("background", "var(--card)")
    card.add_prop("border", "1px solid var(--line)")
    card.add_prop("border-radius", "12px")
    card.add_prop("padding", "14px")
    ss.add(card)

    # .player
    player = Rule(".player")
    player.add_prop("position", "relative")
    player.add_prop("width", "100%")
    player.add_prop("aspect-ratio", "9/16")
    player.add_prop("max-height", "80vh")
    player.add_prop("background", "#000")
    player.add_prop("border-radius", "12px")
    player.add_prop("overflow", "hidden")
    player.add_prop("border", "1px solid var(--line)")
    ss.add(player)

    # .player iframe
    player_iframe = Rule(".player iframe")
    player_iframe.add_prop("position", "absolute")
    player_iframe.add_prop("inset", "0")
    player_iframe.add_prop("width", "100%")
    player_iframe.add_prop("height", "100%")
    player_iframe.add_prop("border", "0")
    ss.add(player_iframe)

    # .ph
    ph = Rule(".ph")
    ph.add_prop("position", "absolute")
    ph.add_prop("inset", "0")
    ph.add_prop("display", "flex")
    ph.add_prop("flex-direction", "column")
    ph.add_prop("gap", "10px")
    ph.add_prop("align-items", "center")
    ph.add_prop("justify-content", "center")
    ph.add_prop("color", "var(--muted)")
    ph.add_prop("text-align", "center")
    ph.add_prop("padding", "26px")
    ss.add(ph)

    # h2
    h2 = Rule("h2")
    h2.add_prop("font-size", "11.5px")
    h2.add_prop("text-transform", "uppercase")
    h2.add_prop("letter-spacing", ".05em")
    h2.add_prop("color", "var(--muted)")
    h2.add_prop("margin", "0 0 8px")
    h2.add_prop("font-weight", "650")
    ss.add(h2)

    # .meta
    meta = Rule(".meta")
    meta.add_prop("color", "var(--muted)")
    meta.add_prop("font-size", "13px")
    ss.add(meta)

    # .strong
    strong = Rule(".strong")
    strong.add_prop("color", "var(--text)")
    strong.add_prop("font-weight", "600")
    ss.add(strong)

    # .stream
    stream = Rule(".stream")
    stream.add_prop("display", "flex")
    stream.add_prop("gap", "10px")
    stream.add_prop("padding", "6px 0")
    stream.add_prop("border-bottom", "1px solid var(--line)")
    stream.add_prop("font-size", "13px")
    ss.add(stream)

    # .stream:last-child
    stream_last = Rule(".stream:last-child")
    stream_last.add_prop("border-bottom", "0")
    ss.add(stream_last)

    # .stream .when
    stream_when = Rule(".stream .when")
    stream_when.add_prop("color", "var(--muted)")
    stream_when.add_prop("white-space", "nowrap")
    stream_when.add_prop("font-variant-numeric", "tabular-nums")
    ss.add(stream_when)

    # .stream .t
    stream_t = Rule(".stream .t")
    stream_t.add_prop("flex", "1")
    stream_t.add_prop("min-width", "0")
    stream_t.add_prop("overflow", "hidden")
    stream_t.add_prop("text-overflow", "ellipsis")
    stream_t.add_prop("white-space", "nowrap")
    ss.add(stream_t)

    # .stream.now
    stream_now = Rule(".stream.now")
    stream_now.add_prop("color", "var(--tt)")
    stream_now.add_prop("font-weight", "650")
    ss.add(stream_now)

    # .hint
    hint = Rule(".hint")
    hint.add_prop("font-size", "12.5px")
    hint.add_prop("color", "var(--muted)")
    hint.add_prop("line-height", "1.45")
    hint.add_prop("margin-top", "10px")
    ss.add(hint)

    # a
    a = Rule("a")
    a.add_prop("color", "var(--tt)")
    ss.add(a)

    # a:hover
    a_hover = Rule("a:hover")
    a_hover.add_prop("text-decoration", "underline")
    ss.add(a_hover)

    # code
    code = Rule("code")
    code.add_prop("background", "rgba(127, 127, 127, .15)")
    code.add_prop("padding", "1px 5px")
    code.add_prop("border-radius", "4px")
    code.add_prop("font-size", "12.5px")
    code.add_prop("font-family", "ui-monospace, SFMono-Regular, Menlo, monospace")
    ss.add(code)

    return ss


def main() -> int:
    parser = argparse.ArgumentParser(description="Generiere TikTok-Live-Viewer.css")
    parser.add_argument("-o", "--output", required=True, help="Zieldatei")
    args = parser.parse_args()

    stylesheet = build_stylesheet()
    css_text = stylesheet.css()

    with open(args.output, "w", encoding="utf-8") as f:
        f.write(css_text)

    return 0


if __name__ == "__main__":
    sys.exit(main())
