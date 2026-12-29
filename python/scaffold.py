#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "684729f28a2f462d9567260368cd607fb6b34af7737ab6a945211958fe1435ec", "source_sha256": "dfd6a832815bc78ecb58431b10453524834452a3a06ecd4777dc4cc10f50476b", "target_language": "python"}
# scaffold.html — portiert nach python
# Quelle: html, workspace@local:skills/github-clones/openclaw/apps/shared/OpenClawKit/Sources/OpenClawKit/Resources/CanvasScaffold/scaffold.html
# auch in: openclaw-css@local:workspace/skills/github-clones/openclaw/apps/shared/OpenClawKit/Sources/OpenClawKit/Resources/CanvasScaffold/scaffold.html
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

import argparse
import html
import textwrap
from dataclasses import dataclass, field
from pathlib import Path


@dataclass
class Raw:
    value: str


@dataclass
class Element:
    tag: str
    attributes: dict[str, str] = field(default_factory=dict)
    children: list[object] = field(default_factory=list)


def el(tag, *children, **attributes):
    return Element(
        tag=tag,
        attributes={key.replace("_", "-"): str(value) for key, value in attributes.items()},
        children=list(children),
    )


def raw(source):
    return Raw(textwrap.dedent(source).strip("\n"))


def serialize(node, depth=0):
    indent = "  " * depth
    if isinstance(node, Raw):
        return node.value
    if isinstance(node, str):
        return html.escape(node, quote=False)

    attributes = "".join(
        f' {name}="{html.escape(value, quote=True)}"'
        for name, value in node.attributes.items()
    )
    if node.tag in {"meta", "canvas"} and not node.children:
        return f"{indent}<{node.tag}{attributes} />"

    if len(node.children) == 1 and isinstance(node.children[0], Raw):
        content = node.children[0].value
        return f"{indent}<{node.tag}{attributes}>\n{content}\n{indent}</{node.tag}>"

    if not node.children:
        return f"{indent}<{node.tag}{attributes}></{node.tag}>"

    if all(isinstance(child, str) for child in node.children):
        content = "".join(html.escape(child, quote=False) for child in node.children)
        return f"{indent}<{node.tag}{attributes}>{content}</{node.tag}>"

    rendered = []
    for child in node.children:
        if isinstance(child, Raw):
            rendered.append(child.value)
        else:
            rendered.append(serialize(child, depth + 1))
    return (
        f"{indent}<{node.tag}{attributes}>\n"
        + "\n".join(rendered)
        + f"\n{indent}</{node.tag}>"
    )


INITIAL_SCRIPT = raw(r"""
(() => {
  try {
    const params = new URLSearchParams(window.location.search);
    const platform = (params.get('platform') || '').trim().toLowerCase();
    if (platform) {
      document.documentElement.dataset.platform = platform;
      return;
    }
    if (/android/i.test(navigator.userAgent || '')) {
      document.documentElement.dataset.platform = 'android';
    } else {
      document.documentElement.dataset.platform = 'ios';
    }
  } catch (_) {}
})();
""")

STYLES = raw(r"""
:root {
  color-scheme: dark;
  --bg: #06070b;
  --panel: rgba(14, 17, 24, 0.74);
  --panel-strong: rgba(18, 23, 32, 0.86);
  --line: rgba(255, 255, 255, 0.1);
  --line-strong: rgba(255, 255, 255, 0.18);
  --text: rgba(255, 255, 255, 0.96);
  --muted: rgba(222, 229, 239, 0.72);
  --soft: rgba(222, 229, 239, 0.5);
  --accent: #8ec5ff;
  --accent-strong: #5b9dff;
  --accent-warm: #ff9159;
  --accent-rose: #ff5fa2;
  --state: #7d8ca3;
  --safe-top: env(safe-area-inset-top, 0px);
  --safe-bottom: env(safe-area-inset-bottom, 0px);
}

html, body {
  height: 100%;
  margin: 0;
}

body {
  font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "SF Pro Text", system-ui, sans-serif;
  background:
    radial-gradient(900px 640px at 12% 10%, rgba(91, 157, 255, 0.36), rgba(0, 0, 0, 0) 58%),
    radial-gradient(840px 600px at 88% 16%, rgba(255, 95, 162, 0.24), rgba(0, 0, 0, 0) 62%),
    radial-gradient(960px 720px at 50% 100%, rgba(255, 145, 89, 0.18), rgba(0, 0, 0, 0) 60%),
    linear-gradient(180deg, #090b11 0%, #05060a 100%);
  color: var(--text);
  overflow: hidden;
}

body::before,
body::after {
  content: "";
  position: fixed;
  inset: -10%;
  pointer-events: none;
}

body::before {
  background:
    repeating-linear-gradient(
      90deg,
      rgba(255, 255, 255, 0.025) 0,
      rgba(255, 255, 255, 0.025) 1px,
      transparent 1px,
      transparent 52px
    ),
    repeating-linear-gradient(
      0deg,
      rgba(255, 255, 255, 0.025) 0,
      rgba(255, 255, 255, 0.025) 1px,
      transparent 1px,
      transparent 52px
    );
  opacity: 0.42;
  transform: rotate(-7deg);
}

body::after {
  background:
    radial-gradient(700px 460px at 20% 18%, rgba(142, 197, 255, 0.18), rgba(0, 0, 0, 0) 62%),
    radial-gradient(720px 520px at 84% 20%, rgba(255, 95, 162, 0.14), rgba(0, 0, 0, 0) 66%),
    radial-gradient(860px 620px at 52% 88%, rgba(255, 145, 89, 0.14), rgba(0, 0, 0, 0) 64%);
  filter: blur(28px);
  opacity: 0.95;
}

body[data-state="connected"] { --state: #61d58b; }
body[data-state="connecting"] { --state: #ffd05f; }
body[data-state="error"] { --state: #ff6d6d; }
body[data-state="offline"] { --state: #95a3b9; }

canvas {
  position: fixed;
  inset: 0;
  width: 100vw;
  height: 100vh;
  display: block;
  z-index: 1;
}

#openclaw-home {
  position: fixed;
  inset: 0;
  z-index: 2;
  display: flex;
  align-items: flex-start;
  justify-content: center;
  padding: calc(var(--safe-top) + 18px) 16px calc(var(--safe-bottom) + 18px);
  box-sizing: border-box;
  overflow-y: auto;
  overflow-x: hidden;
  -webkit-overflow-scrolling: touch;
}

.shell {
  width: min(100%, 760px);
  display: flex;
  flex-direction: column;
  justify-content: flex-start;
  gap: 16px;
  min-height: 100%;
  box-sizing: border-box;
}

.hero {
  position: relative;
  overflow: hidden;
  border-radius: 28px;
  background: linear-gradient(180deg, rgba(18, 24, 34, 0.86), rgba(10, 13, 19, 0.94));
  border: 1px solid var(--line);
  box-shadow: 0 28px 90px rgba(0, 0, 0, 0.42);
  padding: 22px 22px 18px;
}

.hero::before {
  content: "";
  position: absolute;
  inset: -30% auto auto -20%;
  width: 240px;
  height: 240px;
  border-radius: 999px;
  background: radial-gradient(circle, rgba(142, 197, 255, 0.18), rgba(0, 0, 0, 0));
  pointer-events: none;
}

.eyebrow {
  display: inline-flex;
  align-items: center;
  gap: 9px;
  padding: 8px 12px;
  border-radius: 999px;
  background: rgba(255, 255, 255, 0.04);
  border: 1px solid rgba(255, 255, 255, 0.08);
  color: var(--muted);
  font-size: 12px;
  font-weight: 700;
  letter-spacing: 0.06em;
  text-transform: uppercase;
  max-width: 100%;
  box-sizing: border-box;
}

.eyebrow-dot {
  flex: 0 0 auto;
  width: 9px;
  height: 9px;
  border-radius: 999px;
  background: var(--state);
  box-shadow: 0 0 18px color-mix(in srgb, var(--state) 68%, transparent);
}

#openclaw-home-eyebrow {
  min-width: 0;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.hero h1 {
  margin: 18px 0 0;
  font-size: clamp(32px, 7vw, 52px);
  line-height: 0.98;
  letter-spacing: -0.04em;
}

.hero p {
  margin: 14px 0 0;
  font-size: 16px;
  line-height: 1.5;
  color: var(--muted);
  max-width: 32rem;
}

.hero-grid {
  display: grid;
  grid-template-columns: 1.2fr 1fr;
  gap: 12px;
  margin-top: 22px;
}

.meta-card,
.agent-card {
  border-radius: 22px;
  background: var(--panel);
  border: 1px solid var(--line);
  backdrop-filter: blur(18px);
  -webkit-backdrop-filter: blur(18px);
}

.meta-card {
  padding: 16px 16px 15px;
}

.meta-label {
  font-size: 11px;
  letter-spacing: 0.08em;
  text-transform: uppercase;
  color: var(--soft);
}

.meta-value {
  margin-top: 8px;
  font-size: 24px;
  font-weight: 700;
  letter-spacing: -0.03em;
  overflow-wrap: anywhere;
}

.meta-subtitle {
  margin-top: 6px;
  color: var(--muted);
  font-size: 13px;
  line-height: 1.4;
}

.agent-focus {
  display: flex;
  align-items: flex-start;
  gap: 14px;
  margin-top: 8px;
}

.agent-badge {
  width: 56px;
  height: 56px;
  border-radius: 18px;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  background:
    linear-gradient(135deg, rgba(142, 197, 255, 0.22), rgba(91, 157, 255, 0.1)),
    rgba(255, 255, 255, 0.04);
  border: 1px solid rgba(255, 255, 255, 0.12);
  font-size: 24px;
  font-weight: 700;
}

.agent-focus .name {
  font-size: 22px;
  font-weight: 700;
  letter-spacing: -0.03em;
  overflow-wrap: anywhere;
}

.agent-focus .caption {
  margin-top: 4px;
  font-size: 13px;
  color: var(--muted);
}

.section {
  padding: 16px 16px 14px;
}

.section-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  margin-bottom: 12px;
}

.section-title {
  font-size: 14px;
  font-weight: 700;
  color: var(--muted);
}

.section-count {
  font-size: 12px;
  font-weight: 700;
  color: var(--soft);
}

.agent-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 10px;
}

.agent-card {
  padding: 13px 13px 12px;
}

.agent-card.active {
  background: var(--panel-strong);
  border-color: var(--line-strong);
  box-shadow: inset 0 0 0 1px rgba(142, 197, 255, 0.12);
}

.agent-row {
  display: flex;
  align-items: center;
  gap: 10px;
}

.agent-row .badge {
  width: 38px;
  height: 38px;
  border-radius: 14px;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  background: rgba(255, 255, 255, 0.05);
  border: 1px solid rgba(255, 255, 255, 0.08);
  font-size: 16px;
  font-weight: 700;
}

.agent-row .name {
  font-size: 15px;
  font-weight: 700;
  line-height: 1.2;
  overflow-wrap: anywhere;
}

.agent-row .caption {
  margin-top: 3px;
  font-size: 12px;
  color: var(--muted);
}

.empty-state {
  padding: 18px;
  border-radius: 18px;
  background: rgba(255, 255, 255, 0.03);
  border: 1px dashed rgba(255, 255, 255, 0.12);
  color: var(--muted);
  font-size: 14px;
  line-height: 1.45;
}

.footer-note {
  margin-top: 12px;
  color: var(--soft);
  font-size: 12px;
  line-height: 1.45;
}

#openclaw-status {
  position: fixed;
  inset: 0;
  display: none;
  align-items: center;
  justify-content: flex-start;
  flex-direction: column;
  padding-top: calc(var(--safe-top) + 18px);
  pointer-events: none;
  z-index: 3;
}

#openclaw-status .card {
  text-align: center;
  padding: 16px 18px;
  border-radius: 14px;
  background: rgba(18, 18, 22, 0.46);
  border: 1px solid rgba(255, 255, 255, 0.08);
  box-shadow: 0 18px 60px rgba(0, 0, 0, 0.55);
  -webkit-backdrop-filter: blur(14px);
  backdrop-filter: blur(14px);
}

#openclaw-status .title {
  font: 600 20px -apple-system, BlinkMacSystemFont, "SF Pro Display", "SF Pro Text", system-ui, sans-serif;
  color: rgba(255, 255, 255, 0.92);
}

#openclaw-status .subtitle {
  margin-top: 6px;
  font: 500 12px -apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui, sans-serif;
  color: rgba(255, 255, 255, 0.58);
}

@media (max-width: 640px) {
  #openclaw-home {
    padding-left: 12px;
    padding-right: 12px;
  }

  .hero {
    border-radius: 24px;
    padding: 18px 16px 16px;
  }

  .hero-grid,
  .agent-grid {
    grid-template-columns: 1fr;
  }

  .hero h1 {
    font-size: 34px;
  }
}

@media (max-height: 760px) {
  #openclaw-home {
    padding-top: calc(var(--safe-top) + 14px);
    padding-bottom: calc(var(--safe-bottom) + 12px);
  }

  .shell {
    gap: 12px;
  }

  .hero {
    border-radius: 24px;
    padding: 16px 15px 15px;
  }

  .hero h1 {
    margin-top: 14px;
    font-size: clamp(28px, 8vw, 38px);
  }

  .hero p {
    margin-top: 10px;
    font-size: 15px;
    line-height: 1.42;
  }

  .hero-grid {
    margin-top: 18px;
  }

  .meta-card {
    padding: 14px 14px 13px;
  }

  .meta-value {
    font-size: 22px;
  }

  .agent-badge {
    width: 50px;
    height: 50px;
    border-radius: 16px;
    font-size: 22px;
  }

  .agent-focus .name {
    font-size: 20px;
  }

  .section {
    padding: 14px 14px 12px;
  }

  .section-header {
    margin-bottom: 10px;
  }
}

@media (prefers-reduced-motion: reduce) {
  body::before,
  body::after {
    animation: none !important;
  }
}
""")

MAIN_SCRIPT = raw(r"""
(() => {
  const canvas = document.getElementById('openclaw-canvas');
  const ctx = canvas.getContext('2d');
  const statusEl = document.getElementById('openclaw-status');
  const titleEl = document.getElementById('openclaw-status-title');
  const subtitleEl = document.getElementById('openclaw-status-subtitle');
  const home = {
    root: document.getElementById('openclaw-home'),
    eyebrow: document.getElementById('openclaw-home-eyebrow'),
    title: document.getElementById('openclaw-home-title'),
    subtitle: document.getElementById('openclaw-home-subtitle'),
    gateway: document.getElementById('openclaw-home-gateway'),
    gatewayCaption: document.getElementById('openclaw-home-gateway-caption'),
    activeBadge: document.getElementById('openclaw-home-active-badge'),
    activeName: document.getElementById('openclaw-home-active-name'),
    activeCaption: document.getElementById('openclaw-home-active-caption'),
    agentCount: document.getElementById('openclaw-home-agent-count'),
    agentGrid: document.getElementById('openclaw-home-agent-grid'),
    footer: document.getElementById('openclaw-home-footer')
  };
  const debugStatusEnabledByQuery = (() => {
    try {
      const params = new URLSearchParams(window.location.search);
      const raw = params.get('debugStatus') ?? params.get('debug');
      if (!raw) return false;
      const normalized = String(raw).trim().toLowerCase();
      return normalized === '1' || normalized === 'true' || normalized === 'yes';
    } catch (_) {
      return false;
    }
  })();
  let debugStatusEnabled = debugStatusEnabledByQuery;

  function resize() {
    const dpr = window.devicePixelRatio || 1;
    const width = Math.max(1, Math.floor(window.innerWidth * dpr));
    const height = Math.max(1, Math.floor(window.innerHeight * dpr));
    canvas.width = width;
    canvas.height = height;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  }

  function setDebugStatusEnabled(enabled) {
    debugStatusEnabled = !!enabled;
    if (!debugStatusEnabled) {
      statusEl.style.display = 'none';
    }
  }

  function setStatus(title, subtitle) {
    if (!debugStatusEnabled) return;
    if (!title && !subtitle) {
      statusEl.style.display = 'none';
      return;
    }
    statusEl.style.display = 'flex';
    if (typeof title === 'string') titleEl.textContent = title;
    if (typeof subtitle === 'string') subtitleEl.textContent = subtitle;
  }

  function clearChildren(node) {
    while (node.firstChild) node.removeChild(node.firstChild);
  }

  function createAgentCard(agent) {
    const card = document.createElement('div');
    card.className = `agent-card${agent.isActive ? ' active' : ''}`;

    const row = document.createElement('div');
    row.className = 'agent-row';

    const badge = document.createElement('div');
    badge.className = 'badge';
    badge.textContent = agent.badge || 'OC';

    const text = document.createElement('div');

    const name = document.createElement('div');
    name.className = 'name';
    name.textContent = agent.name || agent.id || 'Agent';

    const caption = document.createElement('div');
    caption.className = 'caption';
    caption.textContent = agent.caption || 'Ready';

    text.appendChild(name);
    text.appendChild(caption);
    row.appendChild(badge);
    row.appendChild(text);
    card.appendChild(row);
    return card;
  }

  function renderHome(state) {
    if (!state || typeof state !== 'object') return;

    document.body.dataset.state = state.gatewayState || 'offline';
    home.root.style.display = 'flex';
    home.eyebrow.textContent = state.eyebrow || 'Welcome to OpenClaw';
    home.title.textContent = state.title || 'OpenClaw';
    home.subtitle.textContent = state.subtitle || '';
    home.gateway.textContent = state.gatewayLabel || 'Gateway';
    home.gatewayCaption.textContent = state.gatewayState === 'connected'
      ? `${state.agentCount || 0} agent${state.agentCount === 1 ? '' : 's'} available`
      : (state.activeAgentCaption || 'Connect to load your agents');
    home.activeBadge.textContent = state.activeAgentBadge || 'OC';
    home.activeName.textContent = state.activeAgentName || 'Main';
    home.activeCaption.textContent = state.activeAgentCaption || '';
    home.agentCount.textContent = `${state.agentCount || 0} agent${state.agentCount === 1 ? '' : 's'}`;
    home.footer.textContent = state.footer || '';

    clearChildren(home.agentGrid);
    const agents = Array.isArray(state.agents) ? state.agents : [];
    if (!agents.length) {
      const empty = document.createElement('div');
      empty.className = 'empty-state';
      empty.textContent = state.gatewayState === 'connected'
        ? 'Your gateway is online. Agents will appear here as soon as the current scope reports them.'
        : 'Connect this phone to your gateway and the live agent overview will appear here.';
      home.agentGrid.appendChild(empty);
      return;
    }

    agents.forEach((agent) => {
      home.agentGrid.appendChild(createAgentCard(agent));
    });
  }

  window.addEventListener('resize', resize);
  resize();

  if (!debugStatusEnabled) {
    statusEl.style.display = 'none';
  }

  window.__openclaw = {
    canvas,
    ctx,
    setDebugStatusEnabled,
    setStatus,
    renderHome
  };
})();
""")


def build_document():
    head = el(
        "head",
        el("meta", charset="utf-8"),
        el(
            "meta",
            name="viewport",
            content="width=device-width, initial-scale=1, viewport-fit=cover",
        ),
        el("title", "OpenClaw"),
        el("script", INITIAL_SCRIPT),
        el("style", STYLES),
    )

    eyebrow = el(
        "div",
        el("span", **{"class": "eyebrow-dot"}),
        el("span", "Welcome to OpenClaw", id="openclaw-home-eyebrow"),
        **{"class": "eyebrow"},
    )

    gateway_card = el(
        "div",
        el("div", "Gateway", **{"class": "meta-label"}),
        el("div", "Gateway", id="openclaw-home-gateway", **{"class": "meta-value"}),
        el(
            "div",
            "Connect to load your agents",
            id="openclaw-home-gateway-caption",
            **{"class": "meta-subtitle"},
        ),
        **{"class": "meta-card"},
    )

    active_agent_card = el(
        "div",
        el("div", "Active Agent", **{"class": "meta-label"}),
        el(
            "div",
            el("div", "OC", id="openclaw-home-active-badge", **{"class": "agent-badge"}),
            el(
                "div",
                el("div", "Main", id="openclaw-home-active-name", **{"class": "name"}),
                el(
                    "div",
                    "Connect to load your agents",
                    id="openclaw-home-active-caption",
                    **{"class": "caption"},
                ),
            ),
            **{"class": "agent-focus"},
        ),
        **{"class": "meta-card"},
    )

    hero = el(
        "div",
        eyebrow,
        el(
            "h1",
            "Your phone stays quiet until it is needed",
            id="openclaw-home-title",
        ),
        el(
            "p",
            "Pair this device to your gateway to wake it only for real work, keep a live agent overview handy, and avoid battery-draining background loops.",
            id="openclaw-home-subtitle",
        ),
        el("div", gateway_card, active_agent_card, **{"class": "hero-grid"}),
        **{"class": "hero"},
    )

    agents_section = el(
        "div",
        el(
            "div",
            el("div", "Live agents", **{"class": "section-title"}),
            el("div", "0 agents", id="openclaw-home-agent-count", **{"class": "section-count"}),
            **{"class": "section-header"},
        ),
        el("div", id="openclaw-home-agent-grid", **{"class": "agent-grid"}),
        el(
            "div",
            "When connected, the gateway can wake the phone with a silent push instead of holding an always-on session.",
            id="openclaw-home-footer",
            **{"class": "footer-note"},
        ),
        **{"class": "meta-card section"},
    )

    home = el(
        "div",
        el("div", hero, agents_section, **{"class": "shell"}),
        id="openclaw-home",
    )

    status = el(
        "div",
        el(
            "div",
            el("div", "Ready", id="openclaw-status-title", **{"class": "title"}),
            el(
                "div",
                "Waiting for agent",
                id="openclaw-status-subtitle",
                **{"class": "subtitle"},
            ),
            **{"class": "card"},
        ),
        id="openclaw-status",
    )

    body = el(
        "body",
        el("canvas", id="openclaw-canvas"),
        home,
        status,
        el("script", MAIN_SCRIPT),
        data_state="offline",
    )

    document = el("html", head, body)
    return "<!doctype html>\n" + serialize(document) + "\n"


def main():
    parser = argparse.ArgumentParser(description="Erzeugt das OpenClaw-HTML-Dokument.")
    parser.add_argument("output", help="Datei, in die das HTML-Dokument geschrieben wird")
    args = parser.parse_args()
    Path(args.output).write_text(build_document(), encoding="utf-8")


if __name__ == "__main__":
    main()
