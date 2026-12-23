#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "bd18000398f71167524b9faff66f300fb0a6482b11756beddabc8fbacd07a745", "source_sha256": "045f73ed5e6b97292b82332c0842337c98f9373aaa6bbe92cbfef081271c1d86", "target_language": "python"}
# 1781743218784.css — portiert nach python
# Quelle: css, Projects@abstractions:css/1781743218784.css
# Erzeugt: 2026-12-22 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-

"""
Generiert die CSS-Datei 1781743218784.css strukturiert aus Python-Daten.
"""

import argparse
import sys
from typing import Any


def build_css_rules() -> list[dict[str, Any]]:
    """Baut die CSS-Regeln als strukturierte Daten auf."""
    return [
        {
            "selector": ":root",
            "declarations": {
                "color-scheme": "light",
                "--ink": "#1b1c1f",
                "--muted": "#6c6e75",
                "--faint": "#9a9ca3",
                "--card": "#fff",
                "--line": "#e9eaee",
                "--accent": "#5b5bd6",
                "--accent2": "#7c5cff",
                "--ok": "#22a06b",
                "--err": "#e0533d",
                "--radius": "16px",
                "--shadow": "0 1px 2px rgba(20,20,40,.04),0 6px 20px rgba(20,20,40,.06)",
            },
        },
        {
            "selector": "*",
            "declarations": {
                "box-sizing": "border-box",
            },
        },
        {
            "selector": "body",
            "declarations": {
                "margin": "0",
                "font-family": '-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,Helvetica,Arial,sans-serif',
                "color": "var(--ink)",
                "min-height": "100vh",
                "background": "radial-gradient(1100px 560px at 100% -10%,#e8ecff 0%,rgba(232,236,255,0) 55%),linear-gradient(180deg,#eef1f6,#f7f7f8 42%)",
                "background-attachment": "fixed",
            },
        },
        {
            "selector": ".wrap",
            "declarations": {
                "max-width": "820px",
                "margin": "0 auto",
                "padding": "24px 18px 70px",
            },
        },
        {
            "selector": ".brand",
            "declarations": {
                "display": "flex",
                "align-items": "center",
                "gap": "12px",
                "margin-bottom": "4px",
            },
        },
        {
            "selector": ".mark",
            "declarations": {
                "width": "32px",
                "height": "32px",
                "border-radius": "9px",
                "background": "linear-gradient(135deg,var(--accent),var(--accent2))",
                "box-shadow": "0 4px 12px rgba(91,91,214,.35)",
                "position": "relative",
                "flex": "0 0 auto",
            },
        },
        {
            "selector": ".mark:after",
            "declarations": {
                "content": '""',
                "position": "absolute",
                "inset": "8px",
                "border-radius": "4px",
                "border": "2px solid rgba(255,255,255,.92)",
            },
        },
        {
            "selector": "h1",
            "declarations": {
                "font-size": "21px",
                "margin": "0",
                "font-weight": "700",
            },
        },
        {
            "selector": ".sub",
            "declarations": {
                "color": "var(--muted)",
                "font-size": "13px",
                "margin": "2px 0 16px",
            },
        },
        {
            "selector": ".card",
            "declarations": {
                "background": "var(--card)",
                "border": "1px solid var(--line)",
                "border-radius": "var(--radius)",
                "box-shadow": "var(--shadow)",
                "padding": "16px",
                "margin-bottom": "14px",
            },
        },
        {
            "selector": ".card h2",
            "declarations": {
                "font-size": "14px",
                "margin": "0 0 10px",
            },
        },
        {
            "selector": "label.lab",
            "declarations": {
                "display": "block",
                "font-size": "12px",
                "font-weight": "600",
                "color": "var(--muted)",
                "margin": "8px 0 3px",
            },
        },
        {
            "selector": "input, textarea",
            "declarations": {
                "width": "100%",
                "font-size": "13px",
                "padding": "8px 10px",
                "border": "1px solid var(--line)",
                "border-radius": "9px",
                "font-family": "ui-monospace,Menlo,Consolas,monospace",
                "background": "#fff",
            },
        },
        {
            "selector": "textarea",
            "declarations": {
                "min-height": "90px",
                "white-space": "pre",
                "overflow": "auto",
            },
        },
        {
            "selector": ".row",
            "declarations": {
                "display": "flex",
                "gap": "8px",
                "flex-wrap": "wrap",
                "align-items": "center",
            },
        },
        {
            "selector": ".btn",
            "declarations": {
                "font-size": "13px",
                "font-weight": "600",
                "padding": "8px 14px",
                "border": "1px solid var(--line)",
                "border-radius": "10px",
                "background": "#fff",
                "cursor": "pointer",
                "box-shadow": "var(--shadow)",
                "transition": "transform .1s",
            },
        },
        {
            "selector": ".btn:hover",
            "declarations": {
                "transform": "translateY(-1px)",
            },
        },
        {
            "selector": ".btn.primary",
            "declarations": {
                "background": "linear-gradient(135deg,var(--accent),var(--accent2))",
                "color": "#fff",
                "border-color": "transparent",
            },
        },
        {
            "selector": ".btn.sm",
            "declarations": {
                "padding": "5px 9px",
                "font-size": "12px",
            },
        },
        {
            "selector": ".msg",
            "declarations": {
                "font-size": "12px",
                "margin-left": "6px",
            },
        },
        {
            "selector": ".msg.ok",
            "declarations": {
                "color": "var(--ok)",
            },
        },
        {
            "selector": ".msg.err",
            "declarations": {
                "color": "var(--err)",
            },
        },
        {
            "selector": ".prov",
            "declarations": {
                "border": "1px solid var(--line)",
                "border-radius": "12px",
                "padding": "10px 12px",
                "margin-bottom": "10px",
            },
        },
        {
            "selector": ".prov h3",
            "declarations": {
                "margin": "0 0 6px",
                "font-size": "13.5px",
                "display": "flex",
                "align-items": "center",
                "gap": "8px",
            },
        },
        {
            "selector": ".kv",
            "declarations": {
                "display": "grid",
                "grid-template-columns": "180px 1fr auto",
                "gap": "6px",
                "margin": "4px 0",
                "align-items": "center",
            },
        },
        {
            "selector": ".kv input",
            "declarations": {
                "font-size": "12px",
                "padding": "5px 7px",
            },
        },
        {
            "selector": ".kv .k",
            "declarations": {
                "color": "var(--muted)",
                "font-weight": "600",
            },
        },
        {
            "selector": ".muted",
            "declarations": {
                "color": "var(--faint)",
                "font-size": "13px",
            },
        },
        {
            "selector": ".hide",
            "declarations": {
                "display": "none",
            },
        },
        {
            "selector": ".foot",
            "declarations": {
                "color": "var(--faint)",
                "font-size": "11.5px",
                "text-align": "center",
                "margin-top": "18px",
                "line-height": "1.5",
            },
        },
        {
            "selector": "a",
            "declarations": {
                "color": "var(--accent)",
            },
        },
    ]


def serialize_css(rules: list[dict[str, Any]]) -> str:
    """Serialisiert die CSS-Regeln zu einem String."""
    lines = [
        "/* abstraction-provenance: {\"artifact_sha256\": \"0e3c4358de48ef01be55c7ac9f2668a9a05e21aab197a1e4ff11c329288d4b64\", \"source_sha256\": \"2a82782dc0bc8e7bc041efbc542fd6f2c6d8be90ca245422d2b709c3e5030641\", \"target_language\": \"css\"} */",
        "/* 1781743218784.html — portiert nach css */",
        "/* Quelle: html, Projects@secret-vault-public:secret-vault-public/versions/1781743218784.html */",
        "/* Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py */",
        "",
    ]

    for rule in rules:
        selector = rule["selector"]
        decls = rule["declarations"]

        lines.append(f"{selector} {{")
        for prop, value in decls.items():
            lines.append(f"  {prop}: {value};")
        lines.append("}")
        lines.append("")

    # Entferne die letzte Leerzeile
    if lines and lines[-1] == "":
        lines.pop()

    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Generiert die CSS-Datei 1781743218784.css"
    )
    parser.add_argument(
        "output",
        nargs="?",
        default="1781743218784.css",
        help="Ausgabedatei (Standard: 1781743218784.css)",
    )
    args = parser.parse_args()

    rules = build_css_rules()
    css_content = serialize_css(rules)

    try:
        with open(args.output, "w", encoding="utf-8") as f:
            f.write(css_content)
        print(f"CSS erfolgreich nach {args.output} geschrieben.", file=sys.stderr)
        return 0
    except OSError as e:
        print(f"Fehler beim Schreiben der Datei: {e}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
