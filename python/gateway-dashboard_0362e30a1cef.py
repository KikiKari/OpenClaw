#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "417d3600ff4e5747225cbb7bbb5f09009fd417ae0ee34f142ff1a32538bf84ce", "source_sha256": "ea0eb33b2baa2fe609d171d70b4b6f712df52229f647c3ac02833fc01d629d35", "target_language": "python"}
# gateway-dashboard.html — portiert nach python
# Quelle: html, OpenClaw@main:examples/gateway-dashboard.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

"""Erzeugt das OpenClaw Gateway Dashboard (gateway-dashboard.html) als Datei."""

from __future__ import annotations

import argparse
from collections.abc import Sequence
from html import escape
from pathlib import Path

INDENT = "  "

# Daten der Gateway-Karten
GATEWAYS = [
    ("gw1", "Gateway 1", "gateway1.openclaw.internal"),
    ("gw2", "Gateway 2", "gateway2.openclaw.internal"),
]

# Spaltenkoepfe der Metriktabelle
METRIC_HEADERS = ["Node", "Latency", "Requests", "Status"]

# Clientseitiges Skript (unveraendert uebernommen)
SCRIPT = """\
const GATEWAY_URL = window.OPENCLAW_URL || "http://localhost:8080";

async function pollStatus() {
  try {
    const res = await fetch(`${GATEWAY_URL}/health`);
    const ok = res.ok;
    document.getElementById("cluster-status").textContent = ok ? "Online" : "Degraded";
    document.getElementById("cluster-status").className = `badge ${ok ? "ok" : "warn"}`;
    document.querySelectorAll(".status-dot").forEach(d => d.className = `status-dot ${ok ? "green" : "red"}`);
  } catch {
    document.getElementById("cluster-status").textContent = "Offline";
    document.getElementById("cluster-status").className = "badge error";
  }
}

pollStatus();
setInterval(pollStatus, 5000);"""


def format_attrs(attrs: dict[str, object] | None) -> str:
    """Serialisiert Attribute als HTML-Attributliste."""
    if not attrs:
        return ""
    parts: list[str] = []
    for key, value in attrs.items():
        if value is None:
            parts.append(f" {key}")
        else:
            parts.append(f' {key}="{escape(str(value), quote=True)}"')
    return "".join(parts)


def element(
    name: str,
    attrs: dict[str, object] | None = None,
    children: str | list[str] | None = None,
    level: int = 0,
) -> list[str]:
    """Erzeugt ein Element als Zeilenliste.

    children=None  -> Element ohne Inhalt (nicht geschlossen)
    children=str   -> einzeiliges Element mit Textinhalt
    children=list  -> mehrzeiliges Element mit bereits eingerueckten Kindzeilen
    """
    pad = INDENT * level
    opening = f"{pad}<{name}{format_attrs(attrs)}>"
    if children is None:
        return [opening]
    if isinstance(children, str):
        return [f"{opening}{children}</{name}>"]
    lines = [opening]
    lines.extend(children)
    lines.append(f"{pad}</{name}>")
    return lines


def script_block(code: str, level: int) -> list[str]:
    """Bettet ein Skript eingerueckt in ein <script>-Element ein."""
    pad = INDENT * level
    inner = INDENT * (level + 1)
    lines = [f"{pad}<script>"]
    for line in code.splitlines():
        lines.append(f"{inner}{line}" if line else "")
    lines.append(f"{pad}</script>")
    return lines


def build_document() -> str:
    """Baut das vollstaendige HTML-Dokument."""
    lines: list[str] = ["<!DOCTYPE html>"]

    # --- head ---
    head_children = [
        *element("meta", {"charset": "UTF-8"}, level=2),
        *element(
            "meta",
            {"name": "viewport", "content": "width=device-width, initial-scale=1.0"},
            level=2,
        ),
        *element("title", children="OpenClaw — Gateway Dashboard", level=2),
        *element("link", {"rel": "stylesheet", "href": "gateway-styles.css"}, level=2),
    ]
    head = element("head", children=head_children, level=1)

    # --- header ---
    header_children = [
        *element("h1", children="OpenClaw Cluster", level=2),
        *element(
            "span",
            {"id": "cluster-status", "class": "badge"},
            children="Checking...",
            level=2,
        ),
    ]
    header = element("header", children=header_children, level=1)

    # --- Gateway-Karten ---
    cards: list[str] = []
    for card_id, title, endpoint in GATEWAYS:
        cards.extend(
            element(
                "div",
                {"class": "card", "id": card_id},
                children=[
                    *element("h2", children=title, level=4),
                    *element("p", {"class": "endpoint"}, children=endpoint, level=4),
                    *element("div", {"class": "status-dot"}, children="", level=4),
                ],
                level=3,
            )
        )
    grid_section = element("section", {"class": "grid"}, children=cards, level=2)

    # --- Metriktabelle ---
    header_row = (
        INDENT * 5
        + "<tr>"
        + "".join(f"<th>{escape(column)}</th>" for column in METRIC_HEADERS)
        + "</tr>"
    )
    thead = element("thead", children=[header_row], level=4)
    tbody = element(
        "tbody",
        {"id": "metrics-body"},
        children=[INDENT * 5 + '<tr><td colspan="4">Loading...</td></tr>'],
        level=4,
    )
    table = element("table", children=[*thead, *tbody], level=3)
    metrics_section = element(
        "section",
        {"class": "metrics"},
        children=[
            *element("h2", children="Node Metrics", level=3),
            *table,
        ],
        level=2,
    )

    # --- main ---
    main = element(
        "main",
        children=[*grid_section, "", *metrics_section],
        level=1,
    )

    # --- body ---
    body_children = [
        *header,
        "",
        *main,
        "",
        *script_block(SCRIPT, level=1),
    ]
    body = element("body", children=body_children, level=1)

    # --- html ---
    lines.extend(
        element(
            "html",
            {"lang": "en"},
            children=[*head, *body],
            level=0,
        )
    )
    return "\n".join(lines) + "\n"


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Erzeugt das OpenClaw Gateway Dashboard als HTML-Datei."
    )
    parser.add_argument(
        "output",
        nargs="?",
        default="gateway-dashboard.html",
        help="Pfad der Zieldatei (Standard: gateway-dashboard.html)",
    )
    args = parser.parse_args(argv)

    target = Path(args.output)
    target.write_text(build_document(), encoding="utf-8", newline="\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
