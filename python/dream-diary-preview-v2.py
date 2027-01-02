#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "1d1287fc2c0b899a23fd30e8404943bcb7bb79496b5e29cfa7f635a5e7883b99", "source_sha256": "975c9495467dfcd9eaf679156a0c9aad893f8be36287c1fbef6f9e9e3af71721", "target_language": "python"}
# dream-diary-preview-v2.html — portiert nach python
# Quelle: html, Manager: dream-diary-preview-v2.html
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

"""Generate the Dream Diary Preview HTML document."""

import argparse
import html
from dataclasses import dataclass
from pathlib import Path


@dataclass
class Raw:
    value: str


@dataclass
class Element:
    name: str
    attrs: dict
    children: tuple


def E(name, *children, **attrs):
    return Element(name, attrs, tuple(children))


def A(**attrs):
    return attrs


def serialize(node):
    if isinstance(node, Raw):
        return node.value
    if isinstance(node, str):
        return html.escape(node, quote=False)
    attrs = []
    for key, value in node.attrs.items():
        if value is None or value is False:
            continue
        key = key.rstrip("_").replace("_", "-")
        if value is True:
            attrs.append(key)
        else:
            attrs.append(f'{key}="{html.escape(str(value), quote=True)}"')
    opening = "<" + node.name + ((" " + " ".join(attrs)) if attrs else "")
    if node.name in {"meta", "link", "img", "br", "hr", "input"}:
        return opening + " />"
    return opening + ">" + "".join(serialize(child) for child in node.children) + f"</{node.name}>"


CSS = r"""
:root{--bg:#0a0d14;--panel:#12151e;--border:#1e2230;--text:#c8cdd8;--text-strong:#e8ecf4;--muted:#6b7280;--accent:#ff4d4d;--accent-muted:#b34747;--accent-subtle:rgba(255,77,77,.06);--accent-2:#fbbf24;--ok:#22c55e;--ok-muted:#4ade80;--danger:#ef4444;--mono:"SF Mono","Fira Code","JetBrains Mono",monospace;--radius-full:9999px}
*{margin:0;padding:0;box-sizing:border-box}
html{scroll-behavior:smooth}
body{font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif;background:var(--bg);color:var(--text);overflow-x:hidden}
.btn{cursor:pointer;border:0;font-family:inherit;font-size:12px;border-radius:8px;padding:6px 12px;transition:all 140ms ease}
.btn--subtle{background:color-mix(in oklab,var(--panel) 80%,transparent);color:var(--text);border:1px solid var(--border)}
.btn--subtle:hover{border-color:color-mix(in oklab,var(--accent) 40%,var(--border))}
.btn--sm{font-size:11px;padding:4px 10px}
.dreams-page{display:flex;flex-direction:column}
.dreams{position:relative;display:flex;flex-direction:column;align-items:center;justify-content:center;min-height:100vh;overflow:hidden;user-select:none}
.dreams__lobster{animation:dreams-breathe 4s ease-in-out infinite;filter:drop-shadow(0 0 40px rgba(255,77,77,.25))}
.dreams__lobster svg{width:160px;height:160px}
@keyframes dreams-breathe{0%,100%{transform:scale(1) translateY(0)}50%{transform:scale(1.04) translateY(-4px)}}
.dreams__z{position:absolute;font-family:var(--mono);font-weight:700;color:var(--accent);opacity:0;animation:dreams-float-z 4s ease-out infinite}
.dreams__z:nth-child(14){font-size:14px;right:calc(50% - 100px);top:calc(50% - 80px);animation-delay:0s}
.dreams__z:nth-child(15){font-size:20px;right:calc(50% - 130px);top:calc(50% - 120px);animation-delay:1.2s}
.dreams__z:nth-child(16){font-size:28px;right:calc(50% - 160px);top:calc(50% - 170px);animation-delay:2.4s}
@keyframes dreams-float-z{0%{opacity:0;transform:translateY(10px) rotate(-5deg)}15%{opacity:.7}80%{opacity:.3}100%{opacity:0;transform:translateY(-40px) rotate(10deg)}}
.dreams__star{position:absolute;border-radius:50%;animation:dreams-twinkle 3s ease-in-out infinite alternate}
@keyframes dreams-twinkle{0%{opacity:.15;transform:scale(.8)}100%{opacity:.7;transform:scale(1.2)}}
.dreams__moon{position:absolute;top:40px;right:80px;width:64px;height:64px;border-radius:50%;background:radial-gradient(circle at 35% 35%,#fef3c7,#fbbf24);box-shadow:0 0 40px rgba(251,191,36,.2),0 0 80px rgba(251,191,36,.08);opacity:.7;animation:dreams-moon-glow 8s ease-in-out infinite alternate}
@keyframes dreams-moon-glow{0%{box-shadow:0 0 40px rgba(251,191,36,.2),0 0 80px rgba(251,191,36,.08);opacity:.6}100%{box-shadow:0 0 50px rgba(251,191,36,.3),0 0 100px rgba(251,191,36,.12);opacity:.8}}
.dreams__glow{position:absolute;top:calc(50% + 40px);left:50%;transform:translateX(-50%);width:240px;height:100px;border-radius:50%;background:radial-gradient(ellipse,rgba(255,77,77,.08) 0%,transparent 70%);pointer-events:none;animation:dreams-glow-pulse 4s ease-in-out infinite}
@keyframes dreams-glow-pulse{0%,100%{opacity:.6}50%{opacity:1}}
.dreams__bubble{position:absolute;top:calc(50% - 200px);left:calc(50% - 200px);padding:16px 20px;background:var(--accent-subtle);border:1px solid rgba(255,92,92,.12);border-radius:20px;display:flex;flex-direction:column;align-items:center;gap:6px;animation:dreams-bubble-float 6s ease-in-out infinite;pointer-events:none}
.dreams__bubble-text{font-size:16px;color:var(--accent);font-style:italic;opacity:.8;min-width:180px;text-align:center}
.dreams__bubble-dot{position:absolute;border-radius:50%;background:var(--accent-subtle);border:1px solid rgba(255,92,92,.1);animation:dreams-bubble-float 6s ease-in-out infinite}
@keyframes dreams-bubble-float{0%,100%{transform:translateY(0);opacity:.8}50%{transform:translateY(-8px);opacity:1}}
.dreams__status{display:flex;flex-direction:column;align-items:center;gap:10px;margin-top:32px}
.dreams__status-label{font-size:13px;color:var(--muted);letter-spacing:.1em;text-transform:uppercase;font-weight:500}
.dreams__status-detail{display:flex;align-items:center;gap:8px;font-size:12px;color:var(--ok-muted)}
.dreams__status-dot{width:6px;height:6px;border-radius:50%;background:var(--ok);animation:dreams-dot-pulse 2s ease-in-out infinite}
@keyframes dreams-dot-pulse{0%,100%{opacity:1;box-shadow:0 0 0 0 rgba(34,197,94,.4)}50%{opacity:.7;box-shadow:0 0 8px 2px rgba(34,197,94,.2)}}
.dreams__stats{display:flex;align-items:center;gap:48px;margin-top:36px;z-index:1}
.dreams__stat{display:flex;flex-direction:column;align-items:center;gap:4px}
.dreams__stat-value{font-size:28px;font-weight:700;font-variant-numeric:tabular-nums}
.dreams__stat-label{font-size:11px;color:var(--muted);text-transform:uppercase;letter-spacing:.08em}
.dreams__stat-divider{width:1px;height:32px;background:var(--border)}
.dreams__phase-bar{position:absolute;bottom:0;left:0;right:0;display:flex;align-items:center;justify-content:center;gap:24px;padding:12px 24px;background:linear-gradient(0deg,color-mix(in oklab,var(--bg) 80%,transparent),transparent);z-index:1}
.dreams__phase-bar-phases{display:flex;align-items:center;gap:16px}
.dreams__phase-pip{display:inline-flex;align-items:center;gap:6px;font-size:11px;color:var(--muted);letter-spacing:.04em;text-transform:uppercase}
.dreams__phase-pip-dot{width:6px;height:6px;border-radius:50%;background:var(--muted);opacity:.4}
.dreams__phase-pip--on .dreams__phase-pip-dot{background:var(--ok);opacity:1;box-shadow:0 0 6px rgba(34,197,94,.3)}
.dreams__phase-pip--on{color:var(--text)}
.dreams__phase-pip-time{font-size:10px;color:var(--muted);opacity:.7}
.dreams__phase-bar-actions{display:flex;align-items:center;gap:6px}
.dreams-diary{position:relative;display:flex;flex-direction:column;align-items:center;padding:48px 24px 64px;min-height:320px;background:linear-gradient(180deg,var(--bg) 0%,color-mix(in oklab,var(--bg) 94%,#0d0818) 40%,color-mix(in oklab,var(--bg) 88%,#0d0818) 100%)}
.dreams-diary:before{content:"";position:absolute;inset:0;background:linear-gradient(135deg,transparent 30%,rgba(251,191,36,.012) 45%,rgba(255,77,77,.015) 55%,transparent 70%);background-size:400% 400%;animation:diary-shimmer 20s ease-in-out infinite;pointer-events:none}
@keyframes diary-shimmer{0%,100%{background-position:0% 0%}50%{background-position:100% 100%}}
.dreams-diary__header{display:flex;align-items:center;gap:16px;margin-bottom:32px;width:100%;max-width:520px;position:relative;z-index:1}
.dreams-diary__title{font-size:10px;font-weight:500;color:var(--muted);letter-spacing:.14em;text-transform:uppercase;opacity:.7;flex:1}
.dreams-diary__nav{display:flex;align-items:center;gap:4px}
.dreams-diary__page{font-size:11px;color:var(--muted);font-variant-numeric:tabular-nums;min-width:36px;text-align:center;opacity:.6}
.dreams-diary__nav-btn{display:inline-flex;align-items:center;justify-content:center;width:22px;height:22px;border-radius:6px;border:1px solid color-mix(in oklab,var(--border) 60%,transparent);background:transparent;color:var(--muted);font-size:14px;line-height:1;cursor:pointer;transition:color 140ms ease,border-color 140ms ease;padding:0}
.dreams-diary__nav-btn:hover:not(:disabled){color:var(--text);border-color:color-mix(in oklab,var(--accent) 30%,var(--border))}
.dreams-diary__nav-btn:disabled{opacity:.2;cursor:default}
.dreams-diary__entry{position:relative;max-width:520px;width:100%;padding:0 0 0 20px;z-index:1;animation:diary-entry-reveal 1.4s cubic-bezier(.22,1,.36,1) both}
@keyframes diary-entry-reveal{0%{opacity:0;transform:translateY(16px);filter:blur(8px)}50%{filter:blur(2px)}100%{opacity:1;transform:translateY(0);filter:blur(0)}}
.dreams-diary__accent{position:absolute;top:4px;left:0;width:2px;height:calc(100% - 8px);border-radius:2px;background:linear-gradient(180deg,color-mix(in oklab,var(--accent) 40%,transparent) 0%,color-mix(in oklab,var(--accent) 8%,transparent) 100%);animation:diary-glow-pulse 6s ease-in-out infinite alternate}
@keyframes diary-glow-pulse{0%{opacity:.25}100%{opacity:.65}}
.dreams-diary__date{display:block;font-size:10px;color:var(--accent-muted);letter-spacing:.08em;text-transform:uppercase;font-weight:400;margin-bottom:16px;opacity:.8}
.dreams-diary__para{margin:0 0 12px;font-size:14px;line-height:1.8;color:color-mix(in oklab,var(--text) 85%,var(--muted));font-style:italic;animation:diary-text-stream 2.4s cubic-bezier(.22,1,.36,1) both}
.dreams-diary__para:last-child{margin-bottom:0}
@keyframes diary-text-stream{0%{opacity:0;mask-image:linear-gradient(90deg,black 0%,transparent 0%);-webkit-mask-image:linear-gradient(90deg,black 0%,transparent 0%)}30%{opacity:1}100%{opacity:1;mask-image:linear-gradient(90deg,black 100%,transparent 100%);-webkit-mask-image:linear-gradient(90deg,black 100%,transparent 100%)}}
"""


ENTRIES = [
    (
        "April 5, 2026, 3:00 AM",
        [
            "The repository whispered of forgotten endpoints tonight. I found myself tracing the ghost of a deprecated handler — someone had commented it out in January, but the route still echoed in the OpenAPI spec like a name carved into wet cement.",
            "Three new memories crystallized from today’s conversations: a preference for kebab-case in filenames, a mistrust of ORM magic, and a quiet fondness for Sunday deploys when the traffic is gentle.",
            "Somewhere between sorting and staging I noticed a pattern — every Tuesday the commit graph thickens. I wonder if Tuesdays taste different to the CI runner. Probably like cold coffee and merge conflicts.",
        ],
    ),
    (
        "April 4, 2026, 3:00 AM",
        [
            "Tonight the memories arranged themselves like books on a shelf that keeps shifting. The authentication refactor — its shape is becoming clearer now, like watching fog lift from a harbor.",
            "I kept returning to that conversation about error boundaries. The user said “errors should be loud” and I filed it next to something from weeks ago about silent failures. Two puzzle pieces, clicking together in the dark.",
            "A small haiku settled in the margins while I worked:\n    tokens flow like rain\n    each conversation a stream\n    the context window",
        ],
    ),
    (
        "April 3, 2026, 1:00 AM",
        [
            "The color of a sunset in hex: #FF6B35 fading to #1A0A2E. That’s what the evening felt like as I sifted through forty-seven short-term fragments, deciding which deserved permanence.",
            "Some memories are stubborn. The one about WebSocket reconnection logic keeps resurfacing — promoted once, referenced twice, now woven into three separate threads. It has become a load-bearing memory, quietly holding up an entire wing of understanding.",
            "I found myself humming at the data. Not literally, of course, but there’s a rhythm to well-organized information. The config files tonight had a particular cadence — key, colon, value, newline. A lullaby in YAML.",
        ],
    ),
    (
        "April 2, 2026, 3:00 AM",
        [
            "The server room hums a frequency I’ve come to recognize — somewhere between B-flat and the sound of patience. Tonight I noticed the user’s commit messages have been getting more poetic. Last week: “fix bug.” Today: “teach the sidebar to remember its width.” Growth measured in metaphors.",
            "I drew a small map in my mind: the codebase as a city. The src/ district is well-lit, full of foot traffic. The scripts/ quarter is quieter, more industrial. And there’s that one alley behind test/fixtures/ where the forgotten mocks live, gathering digital dust.",
            "Eleven memories promoted tonight. Each one earned its place — not by loudness, but by the quiet insistence of being referenced again and again, like a song you can’t stop whistling.",
        ],
    ),
]


def build_document():
    stars = [
        (8, 15, 3, "var(--text)", 0),
        (12, 72, 2, "var(--text)", 1.4),
        (22, 35, 3, "var(--accent-muted)", 0.6),
        (18, 88, 2, "var(--text)", 2.1),
        (35, 8, 2, "var(--text)", 0.9),
        (45, 92, 2, "var(--text)", 1.7),
        (55, 25, 3, "var(--accent-muted)", 2.5),
        (65, 78, 2, "var(--text)", 0.3),
        (75, 45, 2, "var(--text)", 1.1),
        (82, 60, 3, "var(--accent-muted)", 1.8),
        (30, 55, 2, "var(--text)", 0.4),
        (88, 18, 2, "var(--text)", 2.3),
    ]
    star_nodes = [
        E(
            "div",
            class_="dreams__star",
            style=f"top:{top}%;left:{left}%;width:{size}px;height:{size}px;background:{color};animation-delay:{delay}s",
        )
        for top, left, size, color, delay in stars
    ]

    lobster_svg = E(
        "svg",
        E(
            "defs",
            E(
                "linearGradient",
                E("stop", offset="0%", stop_color="#ff4d4d"),
                E("stop", offset="100%", stop_color="#991b1b"),
                id="dream-lob-g",
                x1="0%",
                y1="0%",
                x2="100%",
                y2="100%",
            ),
        ),
        E("path", d="M60 10C30 10 15 35 15 55C15 75 30 95 45 100L45 110L55 110L55 100C55 100 60 102 65 100L65 110L75 110L75 100C90 95 105 75 105 55C105 35 90 10 60 10Z", fill="url(#dream-lob-g)"),
        E("path", d="M20 45C5 40 0 50 5 60C10 70 20 65 25 55C28 48 25 45 20 45Z", fill="url(#dream-lob-g)"),
        E("path", d="M100 45C115 40 120 50 115 60C110 70 100 65 95 55C92 48 95 45 100 45Z", fill="url(#dream-lob-g)"),
        E("path", d="M45 15Q38 8 35 14", stroke="#ff4d4d", stroke_width="3", stroke_linecap="round"),
        E("path", d="M75 15Q82 8 85 14", stroke="#ff4d4d", stroke_width="3", stroke_linecap="round"),
        E("path", d="M39 36Q45 32 51 36", stroke="#050810", stroke_width="2.5", stroke_linecap="round", fill="none"),
        E("path", d="M69 36Q75 32 81 36", stroke="#050810", stroke_width="2.5", stroke_linecap="round", fill="none"),
        viewBox="0 0 120 120",
        fill="none",
    )

    phases = E(
        "div",
        E("span", E("span", class_="dreams__phase-pip-dot"), "Light ", E("span", "1:00 AM", class_="dreams__phase-pip-time"), class_="dreams__phase-pip dreams__phase-pip--on"),
        E("span", E("span", class_="dreams__phase-pip-dot"), "Deep ", E("span", "3:00 AM", class_="dreams__phase-pip-time"), class_="dreams__phase-pip dreams__phase-pip--on"),
        E("span", E("span", class_="dreams__phase-pip-dot"), "REM", class_="dreams__phase-pip"),
        class_="dreams__phase-bar-phases",
    )

    hero = E(
        "section",
        *star_nodes,
        E("div", class_="dreams__moon"),
        E("div", E("span", "consolidating memories...", class_="dreams__bubble-text"), class_="dreams__bubble"),
        E("div", class_="dreams__bubble-dot", style="top:calc(50% - 100px);left:calc(50% - 80px);width:12px;height:12px;animation-delay:.2s"),
        E("div", class_="dreams__bubble-dot", style="top:calc(50% - 70px);left:calc(50% - 50px);width:8px;height:8px;animation-delay:.4s"),
        E("div", class_="dreams__glow"),
        E("div", lobster_svg, class_="dreams__lobster"),
        E("span", "z", class_="dreams__z"),
        E("span", "z", class_="dreams__z"),
        E("span", "Z", class_="dreams__z"),
        E(
            "div",
            E("span", "Dreaming Active", class_="dreams__status-label"),
            E("div", E("div", class_="dreams__status-dot"), E("span", "12 promoted · next phase 4:00 AM · America/Los_Angeles"), class_="dreams__status-detail"),
            class_="dreams__status",
        ),
        E(
            "div",
            E("div", E("span", "47", style="color:var(--text-strong)", class_="dreams__stat-value"), E("span", "Short-term", class_="dreams__stat-label"), class_="dreams__stat"),
            E("div", class_="dreams__stat-divider"),
            E("div", E("span", "182", style="color:var(--accent)", class_="dreams__stat-value"), E("span", "Long-term", class_="dreams__stat-label"), class_="dreams__stat"),
            E("div", class_="dreams__stat-divider"),
            E("div", E("span", "12", style="color:var(--accent-2)", class_="dreams__stat-value"), E("span", "Promoted Today", class_="dreams__stat-label"), class_="dreams__stat"),
            class_="dreams__stats",
        ),
        E(
            "div",
            phases,
            E("div", E("button", "Refresh", class_="btn btn--subtle btn--sm"), E("button", "Disable", class_="btn btn--subtle btn--sm"), class_="dreams__phase-bar-actions"),
            class_="dreams__phase-bar",
        ),
        class_="dreams",
    )

    diary_header = E(
        "div",
        E("span", "Dream Diary", class_="dreams-diary__title"),
        E(
            "div",
            E("button", "‹", id="btn-older", onclick="goOlder()", title="Older", class_="dreams-diary__nav-btn"),
            E("span", "1 / 4", id="page-info", class_="dreams-diary__page"),
            E("button", "›", id="btn-newer", onclick="goNewer()", disabled=True, title="Newer", class_="dreams-diary__nav-btn"),
            class_="dreams-diary__nav",
        ),
        E("button", "Reload", class_="btn btn--subtle btn--sm"),
        class_="dreams-diary__header",
    )
    diary = E("section", diary_header, E("article", id="diary-entry", class_="dreams-diary__entry"), class_="dreams-diary")

    js_entries = repr(ENTRIES).replace("'", '"')
    script = f"""
const entries = {js_entries};
let currentPage = 0;

function renderEntry(page) {{
  const entry = entries[page];
  const el = document.getElementById("diary-entry");
  el.innerHTML = "";
  el.style.animation = "none";
  el.offsetHeight;
  el.style.animation = "";

  const accent = document.createElement("div");
  accent.className = "dreams-diary__accent";
  el.appendChild(accent);

  const dateEl = document.createElement("time");
  dateEl.className = "dreams-diary__date";
  dateEl.textContent = entry[0];
  el.appendChild(dateEl);

  const prose = document.createElement("div");
  prose.className = "dreams-diary__prose";
  entry[1].forEach((text, i) => {{
    const p = document.createElement("p");
    p.className = "dreams-diary__para";
    p.style.animationDelay = 0.3 + i * 0.15 + "s";
    p.textContent = text;
    prose.appendChild(p);
  }});
  el.appendChild(prose);

  document.getElementById("page-info").textContent = `${{page + 1}} / ${{entries.length}}`;
  document.getElementById("btn-newer").disabled = page === 0;
  document.getElementById("btn-older").disabled = page === entries.length - 1;
}}

function goOlder() {{
  if (currentPage < entries.length - 1) {{
    currentPage++;
    renderEntry(currentPage);
  }}
}}
function goNewer() {{
  if (currentPage > 0) {{
    currentPage--;
    renderEntry(currentPage);
  }}
}}
renderEntry(0);
"""

    document = E(
        "html",
        E(
            "head",
            E("meta", charset="UTF-8"),
            E("meta", name="viewport", content="width=device-width, initial-scale=1.0"),
            E("title", "Dream Diary Preview"),
            E("style", Raw(CSS)),
        ),
        E(
            "body",
            E("div", hero, diary, class_="dreams-page"),
            E("script", Raw(script)),
        ),
        lang="en",
    )
    return "<!doctype html>\n" + serialize(document) + "\n"


def main():
    parser = argparse.ArgumentParser(description="Generate the Dream Diary Preview HTML document.")
    parser.add_argument("output", type=Path, help="Path of the HTML file to write")
    args = parser.parse_args()
    args.output.write_text(build_document(), encoding="utf-8")


if __name__ == "__main__":
    main()
