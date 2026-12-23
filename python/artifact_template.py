#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "6155a5fad928c37d42c8bd8be69204b7e3565f5e2aa3415b19d4112c4b4f7b2b", "source_sha256": "0a6cf82407246444a7e947e897667ff972bd74f83853e5ad41bf5ab0d9b13d17", "target_language": "python"}
# artifact_template.css — portiert nach python
# Quelle: css, Projects@abstractions:css/artifact_template.css
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
"""
Generiert artifact_template.css strukturell und schreibt es in eine Zieldatei.
"""

import argparse
import sys
from dataclasses import dataclass, field
from typing import Dict, List, Optional


@dataclass
class Declaration:
    property: str
    value: str
    important: bool = False

    def __str__(self) -> str:
        imp = " !important" if self.important else ""
        return f"{self.property}:{self.value}{imp};"


@dataclass
class Rule:
    selector: str
    declarations: List[Declaration] = field(default_factory=list)
    children: List["Rule"] = field(default_factory=list)  # für @keyframes, @media, etc.

    def add_decl(self, prop: str, value: str, important: bool = False) -> "Rule":
        self.declarations.append(Declaration(prop, value, important))
        return self

    def add_child(self, child: "Rule") -> "Rule":
        self.children.append(child)
        return self

    def to_css(self, indent: int = 0) -> str:
        sp = "  " * indent
        lines = []
        if self.selector.startswith("@"):
            lines.append(f"{sp}{self.selector} {{")
        else:
            lines.append(f"{sp}{self.selector} {{")
        for d in self.declarations:
            lines.append(f"{sp}  {d}")
        for child in self.children:
            lines.append(child.to_css(indent + 1))
        lines.append(f"{sp}}}")
        return "\n".join(lines)


@dataclass
class Stylesheet:
    rules: List[Rule] = field(default_factory=list)
    charset: Optional[str] = None

    def add_rule(self, rule: Rule) -> "Stylesheet":
        self.rules.append(rule)
        return self

    def to_css(self) -> str:
        parts = []
        if self.charset:
            parts.append(f"@charset \"{self.charset}\";")
        parts.extend(r.to_css() for r in self.rules)
        return "\n\n".join(parts) + "\n"


def build_stylesheet() -> Stylesheet:
    ss = Stylesheet()

    # :root custom properties
    root = Rule(":root")
    root.add_decl("--bg", "#ffffff") \
        .add_decl("--soft", "#f6f7f9") \
        .add_decl("--line", "#e3e6ea") \
        .add_decl("--text", "#16191d") \
        .add_decl("--muted", "#6b7280") \
        .add_decl("--accent", "#2481cc") \
        .add_decl("--accent-soft", "#e8f2fb") \
        .add_decl("--discord", "#5865f2") \
        .add_decl("--discord-soft", "#eceefe") \
        .add_decl("--ok", "#15803d") \
        .add_decl("--ok-soft", "#e7f6ec") \
        .add_decl("--err", "#b91c1c") \
        .add_decl("--err-soft", "#fdeceb") \
        .add_decl("--warn", "#b45309") \
        .add_decl("--warn-soft", "#fdf3e3") \
        .add_decl("color-scheme", "light")
    ss.add_rule(root)

    # * { box-sizing: border-box }
    ss.add_rule(Rule("*").add_decl("box-sizing", "border-box"))

    # body
    ss.add_rule(Rule("body")
        .add_decl("margin", "0")
        .add_decl("background", "var(--bg)")
        .add_decl("color", "var(--text)")
        .add_decl("font", "15px/1.55 -apple-system,BlinkMacSystemFont,\"Segoe UI\",Roboto,sans-serif"))

    # .wrap
    ss.add_rule(Rule(".wrap")
        .add_decl("max-width", "940px")
        .add_decl("margin", "0 auto")
        .add_decl("padding", "4px 2px 40px"))

    # h1
    ss.add_rule(Rule("h1")
        .add_decl("font-size", "20px")
        .add_decl("margin", "0 0 4px"))

    # h2
    ss.add_rule(Rule("h2")
        .add_decl("font-size", "14px")
        .add_decl("margin", "26px 0 10px")
        .add_decl("text-transform", "uppercase")
        .add_decl("letter-spacing", ".05em")
        .add_decl("color", "var(--muted)")
        .add_decl("font-weight", "650"))

    # .sub
    ss.add_rule(Rule(".sub")
        .add_decl("color", "var(--muted)")
        .add_decl("font-size", "13px")
        .add_decl("margin", "0 0 12px"))

    # .bar
    ss.add_rule(Rule(".bar")
        .add_decl("display", "flex")
        .add_decl("gap", "8px")
        .add_decl("flex-wrap", "wrap")
        .add_decl("align-items", "center")
        .add_decl("margin", "12px 0 6px"))

    # select, input
    ss.add_rule(Rule("select,input")
        .add_decl("font", "inherit")
        .add_decl("border", "1px solid var(--line)")
        .add_decl("border-radius", "8px")
        .add_decl("padding", "7px 10px")
        .add_decl("background", "var(--bg)")
        .add_decl("color", "var(--text)"))

    # button
    btn = Rule("button")
    btn.add_decl("font", "inherit") \
       .add_decl("font-weight", "600") \
       .add_decl("border", "1px solid var(--line)") \
       .add_decl("background", "var(--bg)") \
       .add_decl("color", "var(--text)") \
       .add_decl("border-radius", "8px") \
       .add_decl("padding", "7px 13px") \
       .add_decl("cursor", "pointer")
    ss.add_rule(btn)

    # button.primary
    ss.add_rule(Rule("button.primary")
        .add_decl("background", "var(--accent)")
        .add_decl("border-color", "var(--accent)")
        .add_decl("color", "#fff"))

    # button:disabled
    ss.add_rule(Rule("button:disabled")
        .add_decl("opacity", ".55")
        .add_decl("cursor", "default"))

    # .live
    ss.add_rule(Rule(".live")
        .add_decl("display", "inline-flex")
        .add_decl("align-items", "center")
        .add_decl("gap", "7px")
        .add_decl("font-size", "12.5px")
        .add_decl("color", "var(--muted)")
        .add_decl("font-weight", "600"))

    # .dot
    dot = Rule(".dot")
    dot.add_decl("width", "9px") \
       .add_decl("height", "9px") \
       .add_decl("border-radius", "50%") \
       .add_decl("background", "var(--ok)") \
       .add_decl("animation", "pulse 1.8s infinite")
    ss.add_rule(dot)

    # .dot.paused
    ss.add_rule(Rule(".dot.paused")
        .add_decl("background", "var(--muted)")
        .add_decl("animation", "none"))

    # .dot.err
    ss.add_rule(Rule(".dot.err")
        .add_decl("background", "var(--err)")
        .add_decl("animation", "none"))

    # @keyframes pulse
    keyframes = Rule("@keyframes pulse")
    keyframes.add_child(Rule("0%,100%").add_decl("opacity", "1"))
    keyframes.add_child(Rule("50%").add_decl("opacity", ".3"))
    ss.add_rule(keyframes)

    # .chips
    ss.add_rule(Rule(".chips")
        .add_decl("display", "flex")
        .add_decl("gap", "6px")
        .add_decl("flex-wrap", "wrap")
        .add_decl("margin", "8px 0 4px"))

    # .chip
    chip = Rule(".chip")
    chip.add_decl("font-size", "11.5px") \
        .add_decl("padding", "3px 9px") \
        .add_decl("border-radius", "99px") \
        .add_decl("background", "var(--ok-soft)") \
        .add_decl("color", "var(--ok)") \
        .add_decl("font-weight", "650")
    ss.add_rule(chip)

    # .chip.off
    ss.add_rule(Rule(".chip.off")
        .add_decl("background", "var(--soft)")
        .add_decl("color", "var(--muted)"))

    # .chip.mode
    ss.add_rule(Rule(".chip.mode")
        .add_decl("background", "var(--accent-soft)")
        .add_decl("color", "var(--accent)"))

    # .chip.warn
    ss.add_rule(Rule(".chip.warn")
        .add_decl("background", "var(--warn-soft)")
        .add_decl("color", "var(--warn)"))

    # .card
    ss.add_rule(Rule(".card")
        .add_decl("border", "1px solid var(--line)")
        .add_decl("border-radius", "12px")
        .add_decl("padding", "14px 16px")
        .add_decl("margin-bottom", "10px"))

    # .head
    ss.add_rule(Rule(".head")
        .add_decl("display", "flex")
        .add_decl("gap", "11px")
        .add_decl("align-items", "flex-start"))

    # .avatar
    ss.add_rule(Rule(".avatar")
        .add_decl("width", "38px")
        .add_decl("height", "38px")
        .add_decl("border-radius", "50%")
        .add_decl("object-fit", "cover")
        .add_decl("background", "var(--soft)")
        .add_decl("flex", "none"))

    # .title
    ss.add_rule(Rule(".title")
        .add_decl("font-weight", "650")
        .add_decl("font-size", "15px")
        .add_decl("display", "flex")
        .add_decl("gap", "7px")
        .add_decl("align-items", "center")
        .add_decl("flex-wrap", "wrap"))

    # .meta
    ss.add_rule(Rule(".meta")
        .add_decl("color", "var(--muted)")
        .add_decl("font-size", "12.5px")
        .add_decl("margin-top", "2px"))

    # .desc
    ss.add_rule(Rule(".desc")
        .add_decl("font-size", "13.5px")
        .add_decl("margin-top", "7px")
        .add_decl("white-space", "pre-wrap"))

    # .tag
    tag = Rule(".tag")
    tag.add_decl("font-size", "11px") \
       .add_decl("padding", "2px 7px") \
       .add_decl("border-radius", "5px") \
       .add_decl("background", "var(--soft)") \
       .add_decl("color", "var(--muted)") \
       .add_decl("font-weight", "650")
    ss.add_rule(tag)

    # .tag.tg
    ss.add_rule(Rule(".tag.tg")
        .add_decl("background", "var(--accent-soft)")
        .add_decl("color", "var(--accent)"))

    # .tag.dc
    ss.add_rule(Rule(".tag.dc")
        .add_decl("background", "var(--discord-soft)")
        .add_decl("color", "var(--discord)"))

    # .tag.ok
    ss.add_rule(Rule(".tag.ok")
        .add_decl("background", "var(--ok-soft)")
        .add_decl("color", "var(--ok)"))

    # .tag.no
    ss.add_rule(Rule(".tag.no")
        .add_decl("background", "var(--err-soft)")
        .add_decl("color", "var(--err)"))

    # .score
    ss.add_rule(Rule(".score")
        .add_decl("font-variant-numeric", "tabular-nums")
        .add_decl("font-size", "11.5px")
        .add_decl("color", "var(--muted)")
        .add_decl("border", "1px solid var(--line)")
        .add_decl("border-radius", "5px")
        .add_decl("padding", "1px 6px"))

    # .stream
    ss.add_rule(Rule(".stream")
        .add_decl("max-height", "430px")
        .add_decl("overflow", "auto")
        .add_decl("border", "1px solid var(--line)")
        .add_decl("border-radius", "10px")
        .add_decl("padding", "4px 12px")
        .add_decl("margin-top", "11px")
        .add_decl("background", "var(--soft)"))

    # .post
    post = Rule(".post")
    post.add_decl("border-left", "3px solid var(--accent-soft)") \
        .add_decl("padding", "6px 0 6px 11px") \
        .add_decl("margin", "9px 0") \
        .add_decl("background", "var(--bg)") \
        .add_decl("border-radius", "0 6px 6px 0") \
        .add_decl("padding-right", "8px")
    ss.add_rule(post)

    # .post.fresh
    ss.add_rule(Rule(".post.fresh")
        .add_decl("border-left-color", "var(--ok)")
        .add_decl("background", "#f3fbf5"))

    # .when
    ss.add_rule(Rule(".when")
        .add_decl("color", "var(--muted)")
        .add_decl("font-size", "12px"))

    # .txt
    ss.add_rule(Rule(".txt")
        .add_decl("font-size", "13.5px")
        .add_decl("white-space", "pre-wrap")
        .add_decl("margin-top", "3px")
        .add_decl("word-break", "break-word"))

    # .reac
    ss.add_rule(Rule(".reac")
        .add_decl("font-size", "12px")
        .add_decl("color", "var(--muted)")
        .add_decl("margin-top", "4px"))

    # .new-badge
    ss.add_rule(Rule(".new-badge")
        .add_decl("background", "var(--ok)")
        .add_decl("color", "#fff")
        .add_decl("font-size", "10.5px")
        .add_decl("font-weight", "700")
        .add_decl("padding", "1px 6px")
        .add_decl("border-radius", "4px")
        .add_decl("margin-left", "6px"))

    # .empty
    ss.add_rule(Rule(".empty")
        .add_decl("color", "var(--muted)")
        .add_decl("border", "1px dashed var(--line)")
        .add_decl("border-radius", "10px")
        .add_decl("padding", "16px")
        .add_decl("text-align", "center")
        .add_decl("font-size", "13.5px"))

    # .errbox
    ss.add_rule(Rule(".errbox")
        .add_decl("background", "var(--err-soft)")
        .add_decl("border", "1px solid #f5c6c2")
        .add_decl("color", "var(--err)")
        .add_decl("padding", "9px 12px")
        .add_decl("border-radius", "8px")
        .add_decl("font-size", "13px")
        .add_decl("margin-top", "8px"))

    # .note
    note = Rule(".note")
    note.add_decl("background", "var(--soft)") \
        .add_decl("border", "1px solid var(--line)") \
        .add_decl("border-radius", "10px") \
        .add_decl("padding", "12px 14px") \
        .add_decl("font-size", "13.5px") \
        .add_decl("color", "var(--muted)") \
        .add_decl("margin-top", "18px")
    ss.add_rule(note)

    # .note b
    ss.add_rule(Rule(".note b").add_decl("color", "var(--text)"))

    # code
    ss.add_rule(Rule("code")
        .add_decl("background", "var(--soft)")
        .add_decl("padding", "1px 5px")
        .add_decl("border-radius", "4px")
        .add_decl("font-size", "12.5px")
        .add_decl("font-family", "ui-monospace,SFMono-Regular,Menlo,monospace"))

    # a
    a_rule = Rule("a")
    a_rule.add_decl("color", "var(--accent)") \
          .add_decl("text-decoration", "none")
    ss.add_rule(a_rule)

    # a:hover
    ss.add_rule(Rule("a:hover").add_decl("text-decoration", "underline"))

    # details
    ss.add_rule(Rule("details")
        .add_decl("margin-top", "20px")
        .add_decl("border", "1px solid var(--line)")
        .add_decl("border-radius", "12px")
        .add_decl("padding", "12px 14px"))

    # summary
    ss.add_rule(Rule("summary")
        .add_decl("cursor", "pointer")
        .add_decl("font-weight", "650")
        .add_decl("font-size", "14px"))

    return ss


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Erzeugt artifact_template.css und schreibt es in die angegebene Datei."
    )
    parser.add_argument(
        "output",
        help="Pfad der Zieldatei (z. B. artifact_template.css)"
    )
    args = parser.parse_args()

    stylesheet = build_stylesheet()
    css_text = stylesheet.to_css()

    try:
        with open(args.output, "w", encoding="utf-8") as f:
            f.write(css_text)
    except OSError as e:
        print(f"Fehler beim Schreiben von {args.output}: {e}", file=sys.stderr)
        return 1

    print(f"CSS geschrieben nach {args.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
