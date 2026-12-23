#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "eea79d5361346894d8099a1ba92a6f680c48dd348e6b37871ed26110c24b2179", "source_sha256": "63aefcaed5736baa675c1711ca9e943a6a6ab62c564c553403bbd1cca8a84a8a", "target_language": "python"}
# eval-review.css — portiert nach python
# Quelle: css, Projects@abstractions:css/eval-review.css
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

"""
Generates eval-review.css from a structured Python representation.
Usage: python3 generate_css.py <output-file>
"""

import sys
from dataclasses import dataclass, field
from typing import Any


@dataclass
class CSSRule:
    selector: str
    properties: dict[str, str] = field(default_factory=dict)
    children: list["CSSRule"] = field(default_factory=list)

    def add_property(self, name: str, value: str) -> "CSSRule":
        self.properties[name] = value
        return self

    def add_child(self, child: "CSSRule") -> "CSSRule":
        self.children.append(child)
        return self


@dataclass
class CSSStylesheet:
    rules: list[CSSRule] = field(default_factory=list)

    def add_rule(self, rule: CSSRule) -> CSSRule:
        self.rules.append(rule)
        return rule

    def to_string(self, indent: int = 0) -> str:
        lines: list[str] = []
        for rule in self.rules:
            lines.append(rule.to_string(indent))
        return "\n".join(lines)


def _format_properties(props: dict[str, str], indent: int) -> str:
    if not props:
        return ""
    pad = "  " * (indent + 1)
    return "\n".join(f"{pad}{k}: {v};" for k, v in props.items())


def _format_selector(selector: str, indent: int) -> str:
    return "  " * indent + selector


CSSRule.to_string = lambda self, indent=0: (
    f"{_format_selector(self.selector, indent)} {{\n"
    f"{_format_properties(self.properties, indent)}\n"
    f"{'  ' * indent}}}"
    + (
        "\n" + "\n".join(child.to_string(indent + 1) for child in self.children)
        if self.children
        else ""
    )
)


def build_stylesheet() -> CSSStylesheet:
    ss = CSSStylesheet()

    # ---- :root variables ----
    root = CSSRule(":root")
    vars_ = {
        "--bg": "#faf9f5",
        "--surface": "#ffffff",
        "--border": "#e8e6dc",
        "--text": "#141413",
        "--text-muted": "#b0aea5",
        "--accent": "#d97757",
        "--accent-hover": "#c4613f",
        "--green": "#788c5d",
        "--green-bg": "#eef2e8",
        "--red": "#c44",
        "--red-bg": "#fceaea",
        "--header-bg": "#141413",
        "--header-text": "#faf9f5",
        "--radius": "6px",
    }
    for k, v in vars_.items():
        root.add_property(k, v)
    ss.add_rule(root)

    # ---- * reset ----
    ss.add_rule(CSSRule("*").add_property("box-sizing", "border-box").add_property("margin", "0").add_property("padding", "0"))

    # ---- body ----
    ss.add_rule(
        CSSRule("body")
        .add_property("font-family", "'Lora', Georgia, serif")
        .add_property("background", "var(--bg)")
        .add_property("color", "var(--text)")
        .add_property("height", "100vh")
        .add_property("display", "flex")
        .add_property("flex-direction", "column")
    )

    # ---- Header ----
    header = CSSRule(".header")
    header.add_property("background", "var(--header-bg)").add_property("color", "var(--header-text)").add_property("padding", "1rem 2rem").add_property("display", "flex").add_property("justify-content", "space-between").add_property("align-items", "center").add_property("flex-shrink", "0")
    ss.add_rule(header)

    ss.add_rule(
        CSSRule(".header h1")
        .add_property("font-family", "'Poppins', sans-serif")
        .add_property("font-size", "1.25rem")
        .add_property("font-weight", "600")
    )

    ss.add_rule(
        CSSRule(".header .instructions")
        .add_property("font-size", "0.8rem")
        .add_property("opacity", "0.7")
        .add_property("margin-top", "0.25rem")
    )

    ss.add_rule(
        CSSRule(".header .progress")
        .add_property("font-size", "0.875rem")
        .add_property("opacity", "0.8")
        .add_property("text-align", "right")
    )

    # ---- Main ----
    ss.add_rule(
        CSSRule(".main")
        .add_property("flex", "1")
        .add_property("overflow-y", "auto")
        .add_property("padding", "1.5rem 2rem")
        .add_property("display", "flex")
        .add_property("flex-direction", "column")
        .add_property("gap", "1.25rem")
    )

    # ---- Sections ----
    ss.add_rule(
        CSSRule(".section")
        .add_property("background", "var(--surface)")
        .add_property("border", "1px solid var(--border)")
        .add_property("border-radius", "var(--radius)")
        .add_property("flex-shrink", "0")
    )

    ss.add_rule(
        CSSRule(".section-header")
        .add_property("font-family", "'Poppins', sans-serif")
        .add_property("padding", "0.75rem 1rem")
        .add_property("font-size", "0.75rem")
        .add_property("font-weight", "500")
        .add_property("text-transform", "uppercase")
        .add_property("letter-spacing", "0.05em")
        .add_property("color", "var(--text-muted)")
        .add_property("border-bottom", "1px solid var(--border)")
        .add_property("background", "var(--bg)")
    )

    ss.add_rule(CSSRule(".section-body").add_property("padding", "1rem"))

    # ---- Config badge ----
    badge = CSSRule(".config-badge")
    badge.add_property("display", "inline-block").add_property("padding", "0.2rem 0.625rem").add_property("border-radius", "9999px").add_property("font-family", "'Poppins', sans-serif").add_property("font-size", "0.6875rem").add_property("font-weight", "600").add_property("text-transform", "uppercase").add_property("letter-spacing", "0.03em").add_property("margin-left", "0.75rem").add_property("vertical-align", "middle")
    ss.add_rule(badge)

    ss.add_rule(
        CSSRule(".config-badge.config-primary")
        .add_property("background", "rgba(33, 150, 243, 0.12)")
        .add_property("color", "#1976d2")
    )

    ss.add_rule(
        CSSRule(".config-badge.config-baseline")
        .add_property("background", "rgba(255, 193, 7, 0.15)")
        .add_property("color", "#f57f17")
    )

    # ---- Prompt ----
    ss.add_rule(
        CSSRule(".prompt-text")
        .add_property("white-space", "pre-wrap")
        .add_property("font-size", "0.9375rem")
        .add_property("line-height", "1.6")
    )

    # ---- Outputs ----
    ss.add_rule(
        CSSRule(".output-file")
        .add_property("border", "1px solid var(--border)")
        .add_property("border-radius", "var(--radius)")
        .add_property("overflow", "hidden")
    )

    ss.add_rule(CSSRule(".output-file + .output-file").add_property("margin-top", "1rem"))

    header_rule = CSSRule(".output-file-header")
    header_rule.add_property("padding", "0.5rem 0.75rem").add_property("font-size", "0.8rem").add_property("font-weight", "600").add_property("color", "var(--text-muted)").add_property("background", "var(--bg)").add_property("border-bottom", "1px solid var(--border)").add_property("font-family", "'SF Mono', SFMono-Regular, Consolas, 'Liberation Mono', Menlo, monospace").add_property("display", "flex").add_property("justify-content", "space-between").add_property("align-items", "center")
    ss.add_rule(header_rule)

    dl_btn = CSSRule(".output-file-header .dl-btn")
    dl_btn.add_property("font-size", "0.7rem").add_property("color", "var(--accent)").add_property("text-decoration", "none").add_property("cursor", "pointer").add_property("font-family", "-apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif").add_property("font-weight", "500").add_property("opacity", "0.8")
    ss.add_rule(dl_btn)

    ss.add_rule(
        CSSRule(".output-file-header .dl-btn:hover")
        .add_property("opacity", "1")
        .add_property("text-decoration", "underline")
    )

    content = CSSRule(".output-file-content")
    content.add_property("padding", "0.75rem").add_property("overflow-x", "auto")
    ss.add_rule(content)

    ss.add_rule(
        CSSRule(".output-file-content pre")
        .add_property("font-size", "0.8125rem")
        .add_property("line-height", "1.5")
        .add_property("white-space", "pre-wrap")
        .add_property("word-break", "break-word")
        .add_property("font-family", "'SF Mono', SFMono-Regular, Consolas, 'Liberation Mono', Menlo, monospace")
    )

    ss.add_rule(
        CSSRule(".output-file-content img")
        .add_property("max-width", "100%")
        .add_property("height", "auto")
        .add_property("border-radius", "4px")
    )

    ss.add_rule(
        CSSRule(".output-file-content iframe")
        .add_property("width", "100%")
        .add_property("height", "600px")
        .add_property("border", "none")
    )

    table = CSSRule(".output-file-content table")
    table.add_property("border-collapse", "collapse").add_property("font-size", "0.8125rem").add_property("width", "100%")
    ss.add_rule(table)

    ss.add_rule(
        CSSRule(".output-file-content table td, .output-file-content table th")
        .add_property("border", "1px solid var(--border)")
        .add_property("padding", "0.375rem 0.5rem")
        .add_property("text-align", "left")
    )

    ss.add_rule(
        CSSRule(".output-file-content table th")
        .add_property("background", "var(--bg)")
        .add_property("font-weight", "600")
    )

    dl_link = CSSRule(".output-file-content .download-link")
    dl_link.add_property("display", "inline-flex").add_property("align-items", "center").add_property("gap", "0.5rem").add_property("padding", "0.5rem 1rem").add_property("background", "var(--bg)").add_property("border", "1px solid var(--border)").add_property("border-radius", "4px").add_property("color", "var(--accent)").add_property("text-decoration", "none").add_property("font-size", "0.875rem").add_property("cursor", "pointer")
    ss.add_rule(dl_link)

    ss.add_rule(CSSRule(".output-file-content .download-link:hover").add_property("background", "var(--border)"))

    ss.add_rule(
        CSSRule(".empty-state")
        .add_property("color", "var(--text-muted)")
        .add_property("font-style", "italic")
        .add_property("padding", "2rem")
        .add_property("text-align", "center")
    )

    # ---- Feedback ----
    ss.add_rule(
        CSSRule(".prev-feedback")
        .add_property("background", "var(--bg)")
        .add_property("border", "1px solid var(--border)")
        .add_property("border-radius", "4px")
        .add_property("padding", "0.625rem 0.75rem")
        .add_property("margin-top", "0.75rem")
        .add_property("font-size", "0.8125rem")
        .add_property("color", "var(--text-muted)")
        .add_property("line-height", "1.5")
    )

    ss.add_rule(
        CSSRule(".prev-feedback-label")
        .add_property("font-size", "0.7rem")
        .add_property("font-weight", "600")
        .add_property("text-transform", "uppercase")
        .add_property("letter-spacing", "0.04em")
        .add_property("margin-bottom", "0.25rem")
        .add_property("color", "var(--text-muted)")
    )

    textarea = CSSRule(".feedback-textarea")
    textarea.add_property("width", "100%").add_property("min-height", "100px").add_property("padding", "0.75rem").add_property("border", "1px solid var(--border)").add_property("border-radius", "4px").add_property("font-family", "inherit").add_property("font-size", "0.9375rem").add_property("line-height", "1.5").add_property("resize", "vertical").add_property("color", "var(--text)")
    ss.add_rule(textarea)

    ss.add_rule(
        CSSRule(".feedback-textarea:focus")
        .add_property("outline", "none")
        .add_property("border-color", "var(--accent)")
        .add_property("box-shadow", "0 0 0 3px rgba(37, 99, 235, 0.1)")
    )

    ss.add_rule(
        CSSRule(".feedback-status")
        .add_property("font-size", "0.75rem")
        .add_property("color", "var(--text-muted)")
        .add_property("margin-top", "0.5rem")
        .add_property("min-height", "1.1em")
    )

    # ---- Grades (collapsible) ----
    toggle = CSSRule(".grades-toggle")
    toggle.add_property("display", "flex").add_property("align-items", "center").add_property("cursor", "pointer").add_property("user-select", "none")
    ss.add_rule(toggle)

    ss.add_rule(CSSRule(".grades-toggle:hover").add_property("color", "var(--accent)"))

    arrow = CSSRule(".grades-toggle .arrow")
    arrow.add_property("margin-right", "0.5rem").add_property("transition", "transform 0.15s").add_property("font-size", "0.75rem")
    ss.add_rule(arrow)

    ss.add_rule(CSSRule(".grades-toggle .arrow.open").add_property("transform", "rotate(90deg)"))

    content_rule = CSSRule(".grades-content")
    content_rule.add_property("display", "none").add_property("margin-top", "0.75rem")
    ss.add_rule(content_rule)

    ss.add_rule(CSSRule(".grades-content.open").add_property("display", "block"))

    ss.add_rule(
        CSSRule(".grades-summary")
        .add_property("font-size", "0.875rem")
        .add_property("margin-bottom", "0.75rem")
        .add_property("display", "flex")
        .add_property("align-items", "center")
        .add_property("gap", "0.5rem")
    )

    badge_rule = CSSRule(".grade-badge")
    badge_rule.add_property("display", "inline-block").add_property("padding", "0.125rem 0.5rem").add_property("border-radius", "9999px").add_property("font-size", "0.75rem").add_property("font-weight", "600")
    ss.add_rule(badge_rule)

    ss.add_rule(CSSRule(".grade-pass").add_property("background", "var(--green-bg)").add_property("color", "var(--green)"))
    ss.add_rule(CSSRule(".grade-fail").add_property("background", "var(--red-bg)").add_property("color", "var(--red)"))

    ss.add_rule(CSSRule(".assertion-list").add_property("list-style", "none"))

    item = CSSRule(".assertion-item")
    item.add_property("padding", "0.625rem 0").add_property("border-bottom", "1px solid var(--border)").add_property("font-size", "0.8125rem")
    ss.add_rule(item)

    ss.add_rule(CSSRule(".assertion-item:last-child").add_property("border-bottom", "none"))

    status = CSSRule(".assertion-status")
    status.add_property("font-weight", "600").add_property("margin-right", "0.5rem")
    ss.add_rule(status)

    ss.add_rule(CSSRule(".assertion-status.pass").add_property("color", "var(--green)"))
    ss.add_rule(CSSRule(".assertion-status.fail").add_property("color", "var(--red)"))

    ss.add_rule(
        CSSRule(".assertion-evidence")
        .add_property("color", "var(--text-muted)")
        .add_property("font-size", "0.75rem")
        .add_property("margin-top", "0.25rem")
        .add_property("padding-left", "1.5rem")
    )

    # ---- View tabs ----
    tabs = CSSRule(".view-tabs")
    tabs.add_property("display", "flex").add_property("gap", "0").add_property("padding", "0 2rem").add_property("background", "var(--bg)").add_property("border-bottom", "1px solid var(--border)").add_property("flex-shrink", "0")
    ss.add_rule(tabs)

    tab = CSSRule(".view-tab")
    tab.add_property("font-family", "'Poppins', sans-serif").add_property("padding", "0.625rem 1.25rem").add_property("font-size", "0.8125rem").add_property("font-weight", "500").add_property("cursor", "pointer").add_property("border", "none").add_property("background", "none").add_property("color", "var(--text-muted)").add_property("border-bottom", "2px solid transparent").add_property("transition", "all 0.15s")
    ss.add_rule(tab)

    ss.add_rule(CSSRule(".view-tab:hover").add_property("color", "var(--text)"))

    ss.add_rule(
        CSSRule(".view-tab.active")
        .add_property("color", "var(--accent)")
        .add_property("border-bottom-color", "var(--accent)")
    )

    ss.add_rule(CSSRule(".view-panel").add_property("display", "none"))

    panel = CSSRule(".view-panel.active")
    panel.add_property("display", "flex").add_property("flex-direction", "column").add_property("flex", "1").add_property("overflow", "hidden")
    ss.add_rule(panel)

    # ---- Benchmark view ----
    bench = CSSRule(".benchmark-view")
    bench.add_property("padding", "1.5rem 2rem").add_property("overflow-y", "auto").add_property("flex", "1")
    ss.add_rule(bench)

    table = CSSRule(".benchmark-table")
    table.add_property("border-collapse", "collapse").add_property("background", "var(--surface)").add_property("border", "1px solid var(--border)").add_property("border-radius", "var(--radius)").add_property("font-size", "0.8125rem").add_property("width", "100%").add_property("margin-bottom", "1.5rem")
    ss.add_rule(table)

    ss.add_rule(
        CSSRule(".benchmark-table th, .benchmark-table td")
        .add_property("padding", "0.625rem 0.75rem")
        .add_property("text-align", "left")
        .add_property("border", "1px solid var(--border)")
    )

    th = CSSRule(".benchmark-table th")
    th.add_property("font-family", "'Poppins', sans-serif").add_property("background", "var(--header-bg)").add_property("color", "var(--header-text)").add_property("font-weight", "500").add_property("font-size", "0.75rem").add_property("text-transform", "uppercase").add_property("letter-spacing", "0.04em")
    ss.add_rule(th)

    ss.add_rule(CSSRule(".benchmark-table tr:hover").add_property("background", "var(--bg)"))

    ss.add_rule(CSSRule(".benchmark-table tr.benchmark-row-with").add_property("background", "rgba(33, 150, 243, 0.06)"))
    ss.add_rule(CSSRule(".benchmark-table tr.benchmark-row-without").add_property("background", "rgba(255, 193, 7, 0.06)"))
    ss.add_rule(CSSRule(".benchmark-table tr.benchmark-row-with:hover").add_property("background", "rgba(33, 150, 243, 0.12)"))
    ss.add_rule(CSSRule(".benchmark-table tr.benchmark-row-without:hover").add_property("background", "rgba(255, 193, 7, 0.12)"))

    avg = CSSRule(".benchmark-table tr.benchmark-row-avg")
    avg.add_property("font-weight", "600").add_property("border-top", "2px solid var(--border)")
    ss.add_rule(avg)

    ss.add_rule(CSSRule(".benchmark-table tr.benchmark-row-avg.benchmark-row-with").add_property("background", "rgba(33, 150, 243, 0.12)"))
    ss.add_rule(CSSRule(".benchmark-table tr.benchmark-row-avg.benchmark-row-without").add_property("background", "rgba(255, 193, 7, 0.12)"))

    ss.add_rule(CSSRule(".benchmark-delta-positive").add_property("color", "var(--green)").add_property("font-weight", "600"))
    ss.add_rule(CSSRule(".benchmark-delta-negative").add_property("color", "var(--red)").add_property("font-weight", "600"))

    notes = CSSRule(".benchmark-notes")
    notes.add_property("background", "var(--surface)").add_property("border", "1px solid var(--border)").add_property("border-radius", "var(--radius)").add_property("padding", "1rem")
    ss.add_rule(notes)

    ss.add_rule(
        CSSRule(".benchmark-notes h3")
        .add_property("font-family", "'Poppins', sans-serif")
        .add_property("font-size", "0.875rem")
        .add_property("margin-bottom", "0.75rem")
    )

    ss.add_rule(CSSRule(".benchmark-notes ul").add_property("list-style", "disc").add_property("padding-left", "1.25rem"))

    ss.add_rule(
        CSSRule(".benchmark-notes li")
        .add_property("font-size", "0.8125rem")
        .add_property("line-height", "1.6")
        .add_property("margin-bottom", "0.375rem")
    )

    ss.add_rule(
        CSSRule(".benchmark-empty")
        .add_property("color", "var(--text-muted)")
        .add_property("font-style", "italic")
        .add_property("text-align", "center")
        .add_property("padding", "3rem")
    )

    # ---- Navigation ----
    nav = CSSRule(".nav")
    nav.add_property("display", "flex").add_property("justify-content", "space-between").add_property("align-items", "center").add_property("padding", "1rem 2rem").add_property("border-top", "1px solid var(--border)").add_property("background", "var(--surface)").add_property("flex-shrink", "0")
    ss.add_rule(nav)

    btn = CSSRule(".nav-btn")
    btn.add_property("font-family", "'Poppins', sans-serif").add_property("padding", "0.5rem 1.25rem").add_property("border", "1px solid var(--border)").add_property("border-radius", "var(--radius)").add_property("background", "var(--surface)").add_property("cursor", "pointer").add_property("font-size", "0.875rem").add_property("font-weight", "500").add_property("color", "var(--text)").add_property("transition", "all 0.15s")
    ss.add_rule(btn)

    ss.add_rule(
        CSSRule(".nav-btn:hover:not(:disabled)")
        .add_property("background", "var(--bg)")
        .add_property("border-color", "var(--text-muted)")
    )

    ss.add_rule(
        CSSRule(".nav-btn:disabled")
        .add_property("opacity", "0.4")
        .add_property("cursor", "not-allowed")
    )

    done = CSSRule(".done-btn")
    done.add_property("font-family", "'Poppins', sans-serif").add_property("padding", "0.5rem 1.5rem").add_property("border", "1px solid var(--border)").add_property("border-radius", "var(--radius)").add_property("background", "var(--surface)").add_property("color", "var(--text)").add_property("cursor", "pointer").add_property("font-size", "0.875rem").add_property("font-weight", "500").add_property("transition", "all 0.15s")
    ss.add_rule(done)

    ss.add_rule(
        CSSRule(".done-btn:hover")
        .add_property("background", "var(--bg)")
        .add_property("border-color", "var(--text-muted)")
    )

    ready = CSSRule(".done-btn.ready")
    ready.add_property("border", "none").add_property("background", "var(--accent)").add_property("color", "white").add_property("font-weight", "600")
    ss.add_rule(ready)

    ss.add_rule(CSSRule(".done-btn.ready:hover").add_property("background", "var(--accent-hover)"))

    # ---- Done overlay ----
    overlay = CSSRule(".done-overlay")
    overlay.add_property("display", "none").add_property("position", "fixed").add_property("inset", "0").add_property("background", "rgba(0, 0, 0, 0.5)").add_property("z-index", "100").add_property("justify-content", "center").add_property("align-items", "center")
    ss.add_rule(overlay)

    ss.add_rule(CSSRule(".done-overlay.visible").add_property("display", "flex"))

    card = CSSRule(".done-card")
    card.add_property("background", "var(--surface)").add_property("border-radius", "12px").add_property("padding", "2rem 3rem").add_property("text-align", "center").add_property("box-shadow", "0 20px 60px rgba(0, 0, 0, 0.3)").add_property("max-width", "500px")
    ss.add_rule(card)

    ss.add_rule(CSSRule(".done-card h2").add_property("font-size", "1.5rem").add_property("margin-bottom", "0.5rem"))

    ss.add_rule(
        CSSRule(".done-card p")
        .add_property("color", "var(--text-muted)")
        .add_property("margin-bottom", "1.5rem")
        .add_property("line-height", "1.5")
    )

    btn_row = CSSRule(".done-card .btn-row")
    btn_row.add_property("display", "flex").add_property("gap", "0.5rem").add_property("justify-content", "center")
    ss.add_rule(btn_row)

    card_btn = CSSRule(".done-card button")
    card_btn.add_property("padding", "0.5rem 1.25rem").add_property("border", "1px solid var(--border)").add_property("border-radius", "var(--radius)").add_property("background", "var(--surface)").add_property("cursor", "pointer").add_property("font-size", "0.875rem")
    ss.add_rule(card_btn)

    ss.add_rule(CSSRule(".done-card button:hover").add_property("background", "var(--bg)"))

    # ---- Toast ----
    toast = CSSRule(".toast")
    toast.add_property("position", "fixed").add_property("bottom", "5rem").add_property("left", "50%").add_property("transform", "translateX(-50%)").add_property("background", "var(--header-bg)").add_property("color", "var(--header-text)").add_property("padding", "0.625rem 1.25rem").add_property("border-radius", "var(--radius)").add_property("font-size", "0.875rem").add_property("opacity", "0").add_property("transition", "opacity 0.3s").add_property("pointer-events", "none").add_property("z-index", "200")
    ss.add_rule(toast)

    ss.add_rule(CSSRule(".toast.visible").add_property("opacity", "1"))

    return ss


def main() -> None:
    if len(sys.argv) != 2:
        print(f"Usage: {sys.argv[0]} <output-file>", file=sys.stderr)
        sys.exit(1)

    output_path = sys.argv[1]
    stylesheet = build_stylesheet()
    css_text = stylesheet.to_string()

    # Prepend the provenance comment block
    provenance = (
        "/* abstraction-provenance: {\"artifact_sha256\": \"d20cc8b68fe5b1b7d37694b7d7255c60a870b7de1e05b672f4f91c9dec72f7a1\", "
        "\"source_sha256\": \"32c553ff84db01353f38346d4062c20eca53266e73641dd91fab7299527d9d37\", "
        "\"target_language\": \"css\"} */\n"
        "/* eval-review.html — portiert nach css */\n"
        "/* Quelle: html, Projects@python-hardener:python-hardener/eval-review.html */\n"
        "/* Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py */\n\n"
    )

    with open(output_path, "w", encoding="utf-8") as f:
        f.write(provenance + css_text)


if __name__ == "__main__":
    main()
