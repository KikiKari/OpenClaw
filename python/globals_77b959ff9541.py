#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "4f49b5591951c6c97f0fb65ef0e47c11a243feaec595f509187cc5be3e832c76", "source_sha256": "b88df9f02f19546f5017a166224fb0f62931a65cd0239064afc9de2e7c454027", "target_language": "python"}
# globals.css — portiert nach python
# Quelle: css, Onboarding@main:app/globals.css
# Erzeugt: 2026-12-23 durch ABSTRACTIONS_MANAGER.py

"""Generate globals.css from a structured Python representation."""

from __future__ import annotations

import argparse
import sys
from dataclasses import dataclass, field
from typing import Iterable


@dataclass(slots=True)
class Declaration:
    property: str
    value: str
    important: bool = False

    def __str__(self) -> str:
        suffix = " !important" if self.important else ""
        return f"  {self.property}: {self.value}{suffix};"


@dataclass(slots=True)
class StyleRule:
    selector: str
    declarations: list[Declaration] = field(default_factory=list)

    def add(self, prop: str, value: str, important: bool = False) -> StyleRule:
        self.declarations.append(Declaration(prop, value, important))
        return self

    def __str__(self) -> str:
        if not self.declarations:
            return f"{self.selector} {{ }}"
        body = "\n".join(str(d) for d in self.declarations)
        return f"{self.selector} {{\n{body}\n}}"


@dataclass(slots=True)
class AtRule:
    name: str
    prelude: str
    rules: list[StyleRule | AtRule] = field(default_factory=list)

    def add_rule(self, rule: StyleRule | AtRule) -> AtRule:
        self.rules.append(rule)
        return self

    def __str__(self) -> str:
        header = f"@{self.name} {self.prelude}" if self.prelude else f"@{self.name}"
        if not self.rules:
            return f"{header} {{ }}"
        inner = "\n\n".join(str(r) for r in self.rules)
        return f"{header} {{\n{inner}\n}}"


@dataclass(slots=True)
class KeyframesRule:
    name: str
    keyframes: dict[str, list[Declaration]] = field(default_factory=dict)

    def add_keyframe(self, selector: str, declarations: Iterable[Declaration]) -> KeyframesRule:
        self.keyframes[selector] = list(declarations)
        return self

    def __str__(self) -> str:
        parts = [f"@keyframes {self.name} {{"]
        for selector, decls in self.keyframes.items():
            body = "\n".join(f"    {d}" for d in decls)
            parts.append(f"  {selector} {{\n{body}\n  }}")
        parts.append("}")
        return "\n".join(parts)


@dataclass(slots=True)
class Stylesheet:
    rules: list[StyleRule | AtRule | KeyframesRule | str] = field(default_factory=list)

    def add(self, rule: StyleRule | AtRule | KeyframesRule | str) -> Stylesheet:
        self.rules.append(rule)
        return self

    def __str__(self) -> str:
        return "\n\n".join(str(r) for r in self.rules)


def build_stylesheet() -> Stylesheet:
    ss = Stylesheet()

    # @import "tailwindcss";
    ss.add('@import "tailwindcss";')

    # :root { ... }
    root = StyleRule(":root")
    root_vars = {
        "--bg": "#faf8f4",
        "--surface": "#ffffff",
        "--surface-2": "#f1eee7",
        "--ink": "#1b1a17",
        "--ink-2": "#3c3a34",
        "--muted": "#6e6a61",
        "--line": "#e5e1d8",
        "--line-strong": "#d4cfc3",
        "--accent": "#a8542f",
        "--accent-press": "#8e4526",
        "--accent-tint": "#f1e5dd",
        "--on-accent": "#ffffff",
        "--accent-2": "#2e7d7b",
        "--accent-2-press": "#225e5b",
        "--accent-3": "#c77d2e",
        "--footer-bg": "#191815",
        "--footer-fg": "#efeae0",
        "--footer-muted": "#9a958a",
        "--success": "#2e7d5b",
        "--danger": "#9e3f32",
        "--font-display": '"Iowan Old Style", "Palatino Linotype", Georgia, "Times New Roman", serif',
        "--font-sans": '"Segoe UI", Inter, system-ui, -apple-system, sans-serif',
        "--font-mono": '"Cascadia Code", "SFMono-Regular", Consolas, ui-monospace, monospace',
        "--space-1": "0.25rem",
        "--space-2": "0.5rem",
        "--space-3": "0.75rem",
        "--space-4": "1rem",
        "--space-5": "1.25rem",
        "--space-6": "1.5rem",
        "--space-8": "2rem",
        "--space-10": "2.5rem",
        "--space-12": "3rem",
        "--space-16": "4rem",
        "--space-20": "5rem",
        "--space-24": "6rem",
        "--space-30": "7.5rem",
        "--radius-sm": "0.375rem",
        "--radius-md": "0.625rem",
        "--radius-lg": "1.125rem",
        "--radius-pill": "999px",
        "--shadow-sm": "0 1px 2px rgb(27 26 23 / 6%)",
        "--shadow-md": "0 10px 30px -16px rgb(27 26 23 / 22%)",
        "--shadow-lg": "0 34px 70px -34px rgb(27 26 23 / 32%)",
        "--container": "75rem",
        "--motion-fast": "180ms",
        "--motion-base": "350ms",
        "--motion-slow": "800ms",
        "--ease-out": "cubic-bezier(0.22, 0.61, 0.36, 1)",
    }
    for prop, val in root_vars.items():
        root.add(prop, val)
    ss.add(root)

    # @theme inline { ... }
    theme = AtRule("theme", "inline")
    theme_vars = {
        "--color-bg": "var(--bg)",
        "--color-surface": "var(--surface)",
        "--color-surface-2": "var(--surface-2)",
        "--color-ink": "var(--ink)",
        "--color-ink-2": "var(--ink-2)",
        "--color-muted": "var(--muted)",
        "--color-line": "var(--line)",
        "--color-line-strong": "var(--line-strong)",
        "--color-accent": "var(--accent)",
        "--color-accent-2": "var(--accent-2)",
        "--color-accent-3": "var(--accent-3)",
        "--font-display": "var(--font-display)",
        "--font-sans": "var(--font-sans)",
        "--font-mono": "var(--font-mono)",
    }
    theme_rule = StyleRule(":root")
    for prop, val in theme_vars.items():
        theme_rule.add(prop, val)
    theme.add_rule(theme_rule)
    ss.add(theme)

    # Global styles
    ss.add(StyleRule("*").add("box-sizing", "border-box"))
    ss.add(StyleRule("html").add("scroll-behavior", "smooth"))

    body = StyleRule("body")
    body.add("margin", "0")
    body.add("background", "var(--bg)")
    body.add("color", "var(--ink)")
    body.add("font-family", "var(--font-sans)")
    body.add("line-height", "1.5")
    body.add("-webkit-font-smoothing", "antialiased")
    ss.add(body)

    ss.add(StyleRule("a").add("color", "inherit"))

    form = StyleRule("button, input, textarea")
    form.add("font", "inherit")
    ss.add(form)

    sel = StyleRule("::selection")
    sel.add("background", "var(--accent-tint)")
    sel.add("color", "var(--ink)")
    ss.add(sel)

    # Utility classes
    display = StyleRule(".display")
    display.add("font-family", "var(--font-display)")
    display.add("font-weight", "400")
    display.add("letter-spacing", "-0.022em")
    ss.add(display)

    eyebrow = StyleRule(".eyebrow")
    eyebrow.add("font-family", "var(--font-mono)")
    eyebrow.add("font-size", "0.75rem")
    eyebrow.add("letter-spacing", "0.16em")
    eyebrow.add("text-transform", "uppercase")
    ss.add(eyebrow)

    focus = StyleRule(".focus-ring:focus-visible")
    focus.add("outline", "2px solid var(--accent)")
    focus.add("outline-offset", "4px")
    ss.add(focus)

    content = StyleRule(".content-auto")
    content.add("content-visibility", "auto")
    content.add("contain-intrinsic-size", "1px 800px")
    ss.add(content)

    # @media (prefers-reduced-motion: reduce) { ... }
    media = AtRule("media", "(prefers-reduced-motion: reduce)")
    html_reduce = StyleRule("html")
    html_reduce.add("scroll-behavior", "auto")
    media.add_rule(html_reduce)

    all_reduce = StyleRule("*, *::before, *::after")
    all_reduce.add("animation-duration", "0.01ms", important=True)
    all_reduce.add("animation-iteration-count", "1", important=True)
    all_reduce.add("scroll-behavior", "auto", important=True)
    all_reduce.add("transition-duration", "0.01ms", important=True)
    media.add_rule(all_reduce)
    ss.add(media)

    # Header hiding when data-hero-immersive
    header_hide = StyleRule(
        'body[data-hero-immersive="true"] > header,\n'
        'body[data-hero-immersive="true"] header[data-site-header]'
    )
    header_hide.add("opacity", "0")
    header_hide.add("pointer-events", "none")
    header_hide.add("transition", "opacity 0.4s ease-out")
    ss.add(header_hide)

    # @keyframes dropfall
    dropfall = KeyframesRule("dropfall")
    dropfall.add_keyframe("0%", [
        Declaration("transform", "translateY(0)"),
        Declaration("opacity", "0"),
    ])
    dropfall.add_keyframe("10%", [
        Declaration("opacity", "0.9"),
    ])
    dropfall.add_keyframe("90%", [
        Declaration("opacity", "0.7"),
    ])
    dropfall.add_keyframe("100%", [
        Declaration("transform", "translateY(110vh)"),
        Declaration("opacity", "0"),
    ])
    ss.add(dropfall)

    return ss


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generate globals.css")
    parser.add_argument(
        "-o", "--output",
        required=True,
        help="Path to output CSS file",
    )
    args = parser.parse_args(argv)

    stylesheet = build_stylesheet()
    css_output = str(stylesheet)

    with open(args.output, "w", encoding="utf-8") as f:
        f.write(css_output)
        f.write("\n")

    return 0


if __name__ == "__main__":
    sys.exit(main())
