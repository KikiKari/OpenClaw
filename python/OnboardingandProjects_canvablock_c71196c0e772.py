#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "f07cc0b6890799efcc37d3c6e0061ee4b22a116e5b75a5f305d69aa6b894a78e", "source_sha256": "bd5e8471aaea5c0363d9dc02d463bb9457ebc4a5966d80d8e676c05884c60936", "target_language": "python"}
# OnboardingandProjects_canvablock.css — portiert nach python
# Quelle: css, Projects@abstractions:css/OnboardingandProjects_canvablock.css
# Erzeugt: 2026-12-27 durch ABSTRACTIONS_MANAGER.py

"""Erzeugt die Datei OnboardingandProjects_canvablock.css.

Das Dokument wird aus Datenstrukturen (Kopfkommentare, Token-Gruppen,
Basisregeln, Keyframes, Auswahlregel) zusammengesetzt und als CSS
serialisiert. Der Zielpfad wird ueber einen Parameter uebergeben.
"""

from __future__ import annotations

import argparse
from pathlib import Path
from typing import Sequence

INDENT = "  "

Declaration = tuple[str, str]
Rule = tuple[Sequence[str], Sequence[Declaration]]
Keyframe = tuple[str, Sequence[Rule]]

HEADER: tuple[str, ...] = (
    '/* abstraction-provenance: {"artifact_sha256": "780f336dc86e57cf6c7529620a3f20415b0a1eafe37069e744934473451ad32d", "source_sha256": "96e8663e926f71c6b1a355b794bf7ff5344b02ff0653455b4248fc26545b5836", "target_language": "css"} */',
    "/* OnboardingandProjects_canvablock.html — portiert nach css */",
    "/* Quelle: html, Onboarding@main:docs/appendix/claude-cowork/OnboardingandProjects_canvablock.html */",
    "/* Erzeugt: 2026-12-23 durch ABSTRACTIONS_MANAGER.py */",
)

TOKEN_GROUPS: tuple[tuple[str, Sequence[Declaration]], ...] = (
    (
        "Color tokens",
        (
            ("--bg", "#FAF8F4"),
            ("--surface", "#FFFFFF"),
            ("--surface-2", "#F1EEE7"),
            ("--ink", "#1B1A17"),
            ("--ink-2", "#3C3A34"),
            ("--muted", "#6E6A61"),
            ("--line", "#E5E1D8"),
            ("--line-strong", "#D4CFC3"),
            ("--accent", "#A8542F"),
            ("--accent-press", "#8E4526"),
            ("--accent-tint", "#F1E5DD"),
            ("--on-accent", "#FFFFFF"),
            ("--accent-2", "#2E7D7B"),
            ("--accent-2-press", "#225E5B"),
            ("--accent-3", "#C77D2E"),
            ("--footer-bg", "#191815"),
            ("--footer-fg", "#EFEAE0"),
            ("--footer-muted", "#9A958A"),
        ),
    ),
    (
        "Type tokens",
        (
            ("--font-display", "'Newsreader', Georgia, 'Times New Roman', serif"),
            ("--font-sans", "'Hanken Grotesk', system-ui, -apple-system, sans-serif"),
            ("--font-mono", "'JetBrains Mono', ui-monospace, 'SFMono-Regular', monospace"),
        ),
    ),
    (
        "Radius tokens",
        (
            ("--radius-sm", "6px"),
            ("--radius-md", "10px"),
            ("--radius-lg", "18px"),
            ("--radius-pill", "999px"),
        ),
    ),
    (
        "Shadow tokens",
        (
            ("--shadow-sm", "0 1px 2px rgba(27, 26, 23, .06)"),
            ("--shadow-md", "0 10px 30px -16px rgba(27, 26, 23, .22)"),
            ("--shadow-lg", "0 34px 70px -34px rgba(27, 26, 23, .32)"),
        ),
    ),
)

BASE_RULES: tuple[Rule, ...] = (
    (("*",), (("box-sizing", "border-box"),)),
    (("html", "body"), (("margin", "0"), ("padding", "0"))),
    (("body",), (("background", "var(--bg)"),)),
    (("a",), (("color", "inherit"),)),
)

KEYFRAMES: tuple[Keyframe, ...] = (
    (
        "verbIn",
        (
            (("from",), (("opacity", "0"), ("transform", "translateY(.55em)"))),
            (("to",), (("opacity", "1"), ("transform", "none"))),
        ),
    ),
    (
        "orbFloat",
        (
            (("0%", "100%"), (("transform", "translateY(0)"),)),
            (("50%",), (("transform", "translateY(-9px)"),)),
        ),
    ),
    (
        "orbShimmer",
        (
            (("from",), (("transform", "rotate(0deg)"),)),
            (("to",), (("transform", "rotate(360deg)"),)),
        ),
    ),
    (
        "stripeMove",
        (
            (("from",), (("background-position", "0 0"),)),
            (("to",), (("background-position", "12px 0"),)),
        ),
    ),
    (
        "softGlow",
        (
            (("0%", "100%"), (("opacity", ".55"),)),
            (("50%",), (("opacity", ".9"),)),
        ),
    ),
    (
        "auroraFlicker",
        (
            (("0%",), (("opacity", ".32"),)),
            (("12%",), (("opacity", ".72"),)),
            (("24%",), (("opacity", ".4"),)),
            (("38%",), (("opacity", ".85"),)),
            (("52%",), (("opacity", ".46"),)),
            (("66%",), (("opacity", ".78"),)),
            (("80%",), (("opacity", ".5"),)),
            (("100%",), (("opacity", ".34"),)),
        ),
    ),
    (
        "auroraDrift",
        (
            (
                ("0%", "100%"),
                (("transform", "translateY(0) rotate(0deg) scale(1)"),),
            ),
            (
                ("50%",),
                (("transform", "translateY(-6%) rotate(9deg) scale(1.09)"),),
            ),
        ),
    ),
    (
        "auroraHue",
        (
            (("from",), (("filter", "blur(7px) hue-rotate(-22deg)"),)),
            (("to",), (("filter", "blur(10px) hue-rotate(46deg)"),)),
        ),
    ),
    (
        "heroKenburns",
        (
            (("0%",), (("transform", "scale(1.06) translate(0, 0)"),)),
            (("50%",), (("transform", "scale(1.14) translate(-2.5%, -2%)"),)),
            (("100%",), (("transform", "scale(1.06) translate(0, 0)"),)),
        ),
    ),
    (
        "cloudDrift1",
        (
            (("0%", "100%"), (("transform", "translate(0, 0)"),)),
            (("50%",), (("transform", "translate(10%, -6%)"),)),
        ),
    ),
    (
        "cloudDrift2",
        (
            (("0%", "100%"), (("transform", "translate(0, 0)"),)),
            (("50%",), (("transform", "translate(-9%, 5%)"),)),
        ),
    ),
    (
        "cloudDrift3",
        (
            (("0%", "100%"), (("transform", "translate(0, 0)"),)),
            (("50%",), (("transform", "translate(6%, 8%)"),)),
        ),
    ),
    (
        "auroraSpin",
        (
            (("from",), (("transform", "rotate(0deg)"),)),
            (("to",), (("transform", "rotate(360deg)"),)),
        ),
    ),
    (
        "cloudOrbit",
        (
            (("from",), (("transform", "rotate(0deg)"),)),
            (("to",), (("transform", "rotate(360deg)"),)),
        ),
    ),
)

SELECTION: Rule = (
    ("::selection",),
    (("background", "var(--accent-tint)"), ("color", "var(--ink)")),
)


def render_declarations(
    declarations: Sequence[Declaration], indent: str
) -> str:
    """Serialisiert Deklarationen als eingerueckte CSS-Zeilen."""
    return "".join(f"{indent}{prop}: {value};\n" for prop, value in declarations)


def render_rule(
    selectors: Sequence[str],
    declarations: Sequence[Declaration],
    indent: str = "",
) -> str:
    """Serialisiert eine Regel mit einem oder mehreren Selektoren."""
    head = ",\n".join(f"{indent}{selector}" for selector in selectors)
    body = render_declarations(declarations, indent + INDENT)
    return f"{head} {{\n{body}{indent}}}\n"


def render_keyframes(name: str, steps: Sequence[Rule]) -> str:
    """Serialisiert einen @keyframes-Block mit seinen Schritten."""
    parts = [f"@keyframes {name} {{\n"]
    for selectors, declarations in steps:
        parts.append(render_rule(selectors, declarations, INDENT))
    parts.append("}\n")
    return "".join(parts)


def render_root(groups: Sequence[tuple[str, Sequence[Declaration]]]) -> str:
    """Serialisiert den :root-Block mit thematisch gruppierten Tokens."""
    parts = [":root {\n"]
    for index, (title, declarations) in enumerate(groups):
        if index:
            parts.append("\n")
        parts.append(f"{INDENT}/* ===== {title} ===== */\n")
        parts.append(render_declarations(declarations, INDENT))
    parts.append("}\n")
    return "".join(parts)


def build_stylesheet() -> str:
    """Setzt das vollstaendige CSS-Dokument zusammen."""
    blocks = [render_root(TOKEN_GROUPS)]
    blocks.extend(render_rule(selectors, declarations) for selectors, declarations in BASE_RULES)
    blocks.extend(render_keyframes(name, steps) for name, steps in KEYFRAMES)
    blocks.append(render_rule(SELECTION[0], SELECTION[1]))
    return "\n".join(HEADER) + "\n\n" + "\n".join(blocks)


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Erzeugt OnboardingandProjects_canvablock.css."
    )
    parser.add_argument(
        "output",
        nargs="?",
        default="OnboardingandProjects_canvablock.css",
        help="Zieldatei fuer das erzeugte Stylesheet",
    )
    args = parser.parse_args(argv)

    Path(args.output).write_text(
        build_stylesheet(), encoding="utf-8", newline="\n"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
