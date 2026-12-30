// abstraction-provenance: {"artifact_sha256": "8c7e4edb6fff79357ca74ad4c1239a20da5e646f335a3572376da9817b742265", "source_sha256": "dfd6a832815bc78ecb58431b10453524834452a3a06ecd4777dc4cc10f50476b", "target_language": "c"}
// scaffold.html — portiert nach c
// Quelle: html, Manager: scaffold.html
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>

static void write_platform_script(FILE *out)
{
    fputs(
        "<script>\n"
        "(() => {\n"
        "  try {\n"
        "    const params = new URLSearchParams(window.location.search);\n"
        "    const platform = (params.get('platform') || '').trim().toLowerCase();\n"
        "    if (platform) {\n"
        "      document.documentElement.dataset.platform = platform;\n"
        "      return;\n"
        "    }\n"
        "    if (/android/i.test(navigator.userAgent || '')) {\n"
        "      document.documentElement.dataset.platform = 'android';\n"
        "    } else {\n"
        "      document.documentElement.dataset.platform = 'ios';\n"
        "    }\n"
        "  } catch (_) {}\n"
        "})();\n"
        "</script>\n",
        out);
}

static void write_styles(FILE *out)
{
    fputs(
        "<style>\n"
        ":root{color-scheme:dark;--bg:#06070b;--panel:rgba(14,17,24,.74);--panel-strong:rgba(18,23,32,.86);--line:rgba(255,255,255,.1);--line-strong:rgba(255,255,255,.18);--text:rgba(255,255,255,.96);--muted:rgba(222,229,239,.72);--soft:rgba(222,229,239,.5);--accent:#8ec5ff;--accent-strong:#5b9dff;--accent-warm:#ff9159;--accent-rose:#ff5fa2;--state:#7d8ca3;--safe-top:env(safe-area-inset-top,0px);--safe-bottom:env(safe-area-inset-bottom,0px)}\n"
        "html,body{height:100%;margin:0}\n"
        "body{font-family:-apple-system,BlinkMacSystemFont,\"SF Pro Display\",\"SF Pro Text\",system-ui,sans-serif;background:radial-gradient(900px 640px at 12% 10%,rgba(91,157,255,.36),rgba(0,0,0,0) 58%),radial-gradient(840px 600px at 88% 16%,rgba(255,95,162,.24),rgba(0,0,0,0) 62%),radial-gradient(960px 720px at 50% 100%,rgba(255,145,89,.18),rgba(0,0,0,0) 60%),linear-gradient(180deg,#090b11 0%,#05060a 100%);color:var(--text);overflow:hidden}\n"
        "body::before,body::after{content:\"\";position:fixed;inset:-10%;pointer-events:none}\n"
        "body::before{background:repeating-linear-gradient(90deg,rgba(255,255,255,.025) 0,rgba(255,255,255,.025) 1px,transparent 1px,transparent 52px),repeating-linear-gradient(0deg,rgba(255,255,255,.025) 0,rgba(255,255,255,.025) 1px,transparent 1px,transparent 52px);opacity:.42;transform:rotate(-7deg)}\n"
        "body::after{background:radial-gradient(700px 460px at 20% 18%,rgba(142,197,255,.18),rgba(0,0,0,0) 62%),radial-gradient(720px 520px at 84% 20%,rgba(255,95,162,.14),rgba(0,0,0,0) 66%),radial-gradient(860px 620px at 52% 88%,rgba(255,145,89,.14),rgba(0,0,0,0) 64%);filter:blur(28px);opacity:.95}\n"
        "body[data-state=\"connected\"]{--state:#61d58b}body[data-state=\"connecting\"]{--state:#ffd05f}body[data-state=\"error\"]{--state:#ff6d6d}body[data-state=\"offline\"]{--state:#95a3b9}\n"
        "canvas{position:fixed;inset:0;width:100vw;height:100vh;display:block;z-index:1}\n"
        "#openclaw-home{position:fixed;inset:0;z-index:2;display:flex;align-items:flex-start;justify-content:center;padding:calc(var(--safe-top) + 18px) 16px calc(var(--safe-bottom) + 18px);box-sizing:border-box;overflow-y:auto;overflow-x:hidden;-webkit-overflow-scrolling:touch}\n"
        ".shell{width:min(100%,760px);display:flex;flex-direction:column;justify-content:flex-start;gap:16px;min-height:100%;box-sizing:border-box}\n"
        ".hero{position:relative;overflow:hidden;border-radius:28px;background:linear-gradient(180deg,rgba(18,24,34,.86),rgba(10,13,19,.94));border:1px solid var(--line);box-shadow:0 28px 90px rgba(0,0,0,.42);padding:22px 22px 18px}\n"
        ".hero::before{content:\"\";position:absolute;inset:-30% auto auto -20%;width:240px;height:240px;border-radius:999px;background:radial-gradient(circle,rgba(142,197,255,.18),rgba(0,0,0,0));pointer-events:none}\n"
        ".eyebrow{display:inline-flex;align-items:center;gap:9px;padding:8px 12px;border-radius:999px;background:rgba(255,255,255,.04);border:1px solid rgba(255,255,255,.08);color:var(--muted);font-size:12px;font-weight:700;letter-spacing:.06em;text-transform:uppercase;max-width:100%;box-sizing:border-box}\n"
        ".eyebrow-dot{flex:0 0 auto;width:9px;height:9px;border-radius:999px;background:var(--state);box-shadow:0 0 18px color-mix(in srgb,var(--state) 68%,transparent)}\n"
        "#openclaw-home-eyebrow{min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}\n"
        ".hero h1{margin:18px 0 0;font-size:clamp(32px,7vw,52px);line-height:.98;letter-spacing:-.04em}\n"
        ".hero p{margin:14px 0 0;font-size:16px;line-height:1.5;color:var(--muted);max-width:32rem}\n"
        ".hero-grid{display:grid;grid-template-columns:1.2fr 1fr;gap:12px;margin-top:22px}\n"
        ".meta-card,.agent-card{border-radius:22px;background:var(--panel);border:1px solid var(--line);backdrop-filter:blur(18px);-webkit-backdrop-filter:blur(18px)}\n"
        ".meta-card{padding:16px 16px 15px}\n"
        ".meta-label{font-size:11px;letter-spacing:.08em;text-transform:uppercase;color:var(--soft)}\n"
        ".meta-value{margin-top:8px;font-size:24px;font-weight:700;letter-spacing:-.03em;overflow-wrap:anywhere}\n"
        ".meta-subtitle{margin-top:6px;color:var(--muted);font-size:13px;line-height:1.4}\n"
        ".agent-focus{display:flex;align-items:flex-start;gap:14px;margin-top:8px}\n"
        ".agent-badge{width:56px;height:56px;border-radius:18px;display:inline-flex;align-items:center;justify-content:center;background:linear-gradient(135deg,rgba(142,197,255,.22),rgba(91,157,255,.1)),rgba(255,255,255,.04);border:1px solid rgba(255,255,255,.12);font-size:24px;font-weight:700}\n"
        ".agent-focus .name{font-size:22px;font-weight:700;letter-spacing:-.03em;overflow-wrap:anywhere}\n"
        ".agent-focus .caption{margin-top:4px;font-size:13px;color:var(--muted)}\n"
        ".section{padding:16px 16px 14px}\n"
        ".section-header{display:flex;align-items:center;justify-content:space-between;gap:12px;margin-bottom:12px}\n"
        ".section-title{font-size:14px;font-weight:700;color:var(--muted)}\n"
        ".section-count{font-size:12px;font-weight:700;color:var(--soft)}\n"
        ".agent-grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:10px}\n"
        ".agent-card{padding:13px 13px 12px}\n"
        ".agent-card.active{background:var(--panel-strong);border-color:var(--line-strong);box-shadow:inset 0 0 0 1px rgba(142,197,255,.12)}\n"
        ".agent-row{display:flex;align-items:center;gap:10px}\n"
        ".agent-row .badge{width:38px;height:38px;border-radius:14px;display:inline-flex;align-items:center;justify-content:center;background:rgba(255,255,255,.05);border:1px solid rgba(255,255,255,.08);font-size:16px;font-weight:700}\n"
        ".agent-row .name{font-size:15px;font-weight:700;line-height:1.2;overflow-wrap:anywhere}\n"
        ".agent-row .caption{margin-top:3px;font-size:12px;color:var(--muted)}\n"
        ".empty-state{padding:18px;border-radius:18px;background:rgba(255,255,255,.03);border:1px dashed rgba(255,255,255,.12);color:var(--muted);font-size:14px;line-height:1.45}\n"
        ".footer-note{margin-top:12px;color:var(--soft);font-size:12px;line-height:1.45}\n"
        "#openclaw-status{position:fixed;inset:0;display:none;align-items:center;justify-content:flex-start;flex-direction:column;padding-top:calc(var(--safe-top) + 18px);pointer-events:none;z-index:3}\n"
        "#openclaw-status .card{text-align:center;padding:16px 18px;border-radius:14px;background:rgba(18,18,22,.46);border:1px solid rgba(255,255,255,.08);box-shadow:0 18px 60px rgba(0,0,0,.55);-webkit-backdrop-filter:blur(14px);backdrop-filter:blur(14px)}\n"
        "#openclaw-status .title{font:600 20px -apple-system,BlinkMacSystemFont,\"SF Pro Display\",\"SF Pro Text\",system-ui,sans-serif;color:rgba(255,255,255,.92)}\n"
        "#openclaw-status .subtitle{margin-top:6px;font:500 12px -apple-system,BlinkMacSystemFont,\"SF Pro Text\",system-ui,sans-serif;color:rgba(255,255,255,.58)}\n"
        "@media(max-width:640px){#openclaw-home{padding-left:12px;padding-right:12px}.hero{border-radius:24px;padding:18px 16px 16px}.hero-grid,.agent-grid{grid-template-columns:1fr}.hero h1{font-size:34px}}\n"
        "@media(max-height:760px){#openclaw-home{padding-top:calc(var(--safe-top) + 14px);padding-bottom:calc(var(--safe-bottom) + 12px)}.shell{gap:12px}.hero{border-radius:24px;padding:16px 15px 15px}.hero h1{margin-top:14px;font-size:clamp(28px,8vw,38px)}.hero p{margin-top:10px;font-size:15px;line-height:1.42}.hero-grid{margin-top:18px}.meta-card{padding:14px 14px 13px}.meta-value{font-size:22px}.agent-badge{width:50px;height:50px;border-radius:16px;font-size:22px}.agent-focus .name{font-size:20px}.section{padding:14px 14px 12px}.section-header{margin-bottom:10px}}\n"
        "@media(prefers-reduced-motion:reduce){body::before,body::after{animation:none!important}}\n"
        "</style>\n",
        out);
}

static void write_head(FILE *out)
{
    fputs(
        "<!doctype html>\n"
        "<html>\n"
        "  <head>\n"
        "    <meta charset=\"utf-8\" />\n"
        "    <meta name=\"viewport\" content=\"width=device-width, initial-scale=1, viewport-fit=cover\" />\n"
        "    <title>OpenClaw</title>\n",
        out);
    write_platform_script(out);
    write_styles(out);
    fputs("  </head>\n", out);
}

static void write_hero(FILE *out)
{
    fputs(
        "        <div class=\"hero\">\n"
        "          <div class=\"eyebrow\">\n"
        "            <span class=\"eyebrow-dot\"></span>\n"
        "            <span id=\"openclaw-home-eyebrow\">Welcome to OpenClaw</span>\n"
        "          </div>\n"
        "          <h1 id=\"openclaw-home-title\">Your phone stays quiet until it is needed</h1>\n"
        "          <p id=\"openclaw-home-subtitle\">\n"
        "            Pair this device to your gateway to wake it only for real work, keep a live agent overview handy, and avoid battery-draining background loops.\n"
        "          </p>\n"
        "          <div class=\"hero-grid\">\n"
        "            <div class=\"meta-card\">\n"
        "              <div class=\"meta-label\">Gateway</div>\n"
        "              <div class=\"meta-value\" id=\"openclaw-home-gateway\">Gateway</div>\n"
        "              <div class=\"meta-subtitle\" id=\"openclaw-home-gateway-caption\">Connect to load your agents</div>\n"
        "            </div>\n"
        "            <div class=\"meta-card\">\n"
        "              <div class=\"meta-label\">Active Agent</div>\n"
        "              <div class=\"agent-focus\">\n"
        "                <div class=\"agent-badge\" id=\"openclaw-home-active-badge\">OC</div>\n"
        "                <div>\n"
        "                  <div class=\"name\" id=\"openclaw-home-active-name\">Main</div>\n"
        "                  <div class=\"caption\" id=\"openclaw-home-active-caption\">Connect to load your agents</div>\n"
        "                </div>\n"
        "              </div>\n"
        "            </div>\n"
        "          </div>\n"
        "        </div>\n",
        out);
}

static void write_agents_section(FILE *out)
{
    fputs(
        "        <div class=\"meta-card section\">\n"
        "          <div class=\"section-header\">\n"
        "            <div class=\"section-title\">Live agents</div>\n"
        "            <div class=\"section-count\" id=\"openclaw-home-agent-count\">0 agents</div>\n"
        "          </div>\n"
        "          <div class=\"agent-grid\" id=\"openclaw-home-agent-grid\"></div>\n"
        "          <div class=\"footer-note\" id=\"openclaw-home-footer\">\n"
        "            When connected, the gateway can wake the phone with a silent push instead of holding an always-on session.\n"
        "          </div>\n"
        "        </div>\n",
        out);
}

static void write_status_panel(FILE *out)
{
    fputs(
        "    <div id=\"openclaw-status\">\n"
        "      <div class=\"card\">\n"
        "        <div class=\"title\" id=\"openclaw-status-title\">Ready</div>\n"
        "        <div class=\"subtitle\" id=\"openclaw-status-subtitle\">Waiting for agent</div>\n"
        "      </div>\n"
        "    </div>\n",
        out);
}

static void write_application_script(FILE *out)
{
    fputs(
        "<script>\n"
        "(() => {\n"
        "  const canvas = document.getElementById('openclaw-canvas');\n"
        "  const ctx = canvas.getContext('2d');\n"
        "  const statusEl = document.getElementById('openclaw-status');\n"
        "  const titleEl = document.getElementById('openclaw-status-title');\n"
        "  const subtitleEl = document.getElementById('openclaw-status-subtitle');\n"
        "  const home = {\n"
        "    root: document.getElementById('openclaw-home'),\n"
        "    eyebrow: document.getElementById('openclaw-home-eyebrow'),\n"
        "    title: document.getElementById('openclaw-home-title'),\n"
        "    subtitle: document.getElementById('openclaw-home-subtitle'),\n"
        "    gateway: document.getElementById('openclaw-home-gateway'),\n"
        "    gatewayCaption: document.getElementById('openclaw-home-gateway-caption'),\n"
        "    activeBadge: document.getElementById('openclaw-home-active-badge'),\n"
        "    activeName: document.getElementById('openclaw-home-active-name'),\n"
        "    activeCaption: document.getElementById('openclaw-home-active-caption'),\n"
        "    agentCount: document.getElementById('openclaw-home-agent-count'),\n"
        "    agentGrid: document.getElementById('openclaw-home-agent-grid'),\n"
        "    footer: document.getElementById('openclaw-home-footer')\n"
        "  };\n"
        "  const debugStatusEnabledByQuery = (() => {\n"
        "    try {\n"
        "      const params = new URLSearchParams(window.location.search);\n"
        "      const raw = params.get('debugStatus') ?? params.get('debug');\n"
        "      if (!raw) return false;\n"
        "      const normalized = String(raw).trim().toLowerCase();\n"
        "      return normalized === '1' || normalized === 'true' || normalized === 'yes';\n"
        "    } catch (_) {\n"
        "      return false;\n"
        "    }\n"
        "  })();\n"
        "  let debugStatusEnabled = debugStatusEnabledByQuery;\n"
        "  function resize() {\n"
        "    const dpr = window.devicePixelRatio || 1;\n"
        "    const width = Math.max(1, Math.floor(window.innerWidth * dpr));\n"
        "    const height = Math.max(1, Math.floor(window.innerHeight * dpr));\n"
        "    canvas.width = width;\n"
        "    canvas.height = height;\n"
        "    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);\n"
        "  }\n"
        "  function setDebugStatusEnabled(enabled) {\n"
        "    debugStatusEnabled = !!enabled;\n"
        "    if (!debugStatusEnabled) statusEl.style.display = 'none';\n"
        "  }\n"
        "  function setStatus(title, subtitle) {\n"
        "    if (!debugStatusEnabled) return;\n"
        "    if (!title && !subtitle) {\n"
        "      statusEl.style.display = 'none';\n"
        "      return;\n"
        "    }\n"
        "    statusEl.style.display = 'flex';\n"
        "    if (typeof title === 'string') titleEl.textContent = title;\n"
        "    if (typeof subtitle === 'string') subtitleEl.textContent = subtitle;\n"
        "  }\n"
        "  function clearChildren(node) {\n"
        "    while (node.firstChild) node.removeChild(node.firstChild);\n"
        "  }\n"
        "  function createAgentCard(agent) {\n"
        "    const card = document.createElement('div');\n"
        "    card.className = `agent-card${agent.isActive ? ' active' : ''}`;\n"
        "    const row = document.createElement('div');\n"
        "    row.className = 'agent-row';\n"
        "    const badge = document.createElement('div');\n"
        "    badge.className = 'badge';\n"
        "    badge.textContent = agent.badge || 'OC';\n"
        "    const text = document.createElement('div');\n"
        "    const name = document.createElement('div');\n"
        "    name.className = 'name';\n"
        "    name.textContent = agent.name || agent.id || 'Agent';\n"
        "    const caption = document.createElement('div');\n"
        "    caption.className = 'caption';\n"
        "    caption.textContent = agent.caption || 'Ready';\n"
        "    text.appendChild(name);\n"
        "    text.appendChild(caption);\n"
        "    row.appendChild(badge);\n"
        "    row.appendChild(text);\n"
        "    card.appendChild(row);\n"
        "    return card;\n"
        "  }\n"
        "  function renderHome(state) {\n"
        "    if (!state || typeof state !== 'object') return;\n"
        "    document.body.dataset.state = state.gatewayState || 'offline';\n"
        "    home.root.style.display = 'flex';\n"
        "    home.eyebrow.textContent = state.eyebrow || 'Welcome to OpenClaw';\n"
        "    home.title.textContent = state.title || 'OpenClaw';\n"
        "    home.subtitle.textContent = state.subtitle || '';\n"
        "    home.gateway.textContent = state.gatewayLabel || 'Gateway';\n"
        "    home.gatewayCaption.textContent = state.gatewayState === 'connected'\n"
        "      ? `${state.agentCount || 0} agent${state.agentCount === 1 ? '' : 's'} available`\n"
        "      : (state.activeAgentCaption || 'Connect to load your agents');\n"
        "    home.activeBadge.textContent = state.activeAgentBadge || 'OC';\n"
        "    home.activeName.textContent = state.activeAgentName || 'Main';\n"
        "    home.activeCaption.textContent = state.activeAgentCaption || '';\n"
        "    home.agentCount.textContent = `${state.agentCount || 0} agent${state.agentCount === 1 ? '' : 's'}`;\n"
        "    home.footer.textContent = state.footer || '';\n"
        "    clearChildren(home.agentGrid);\n"
        "    const agents = Array.isArray(state.agents) ? state.agents : [];\n"
        "    if (!agents.length) {\n"
        "      const empty = document.createElement('div');\n"
        "      empty.className = 'empty-state';\n"
        "      empty.textContent = state.gatewayState === 'connected'\n"
        "        ? 'Your gateway is online. Agents will appear here as soon as the current scope reports them.'\n"
        "        : 'Connect this phone to your gateway and the live agent overview will appear here.';\n"
        "      home.agentGrid.appendChild(empty);\n"
        "      return;\n"
        "    }\n"
        "    agents.forEach((agent) => {\n"
        "      home.agentGrid.appendChild(createAgentCard(agent));\n"
        "    });\n"
        "  }\n"
        "  window.addEventListener('resize', resize);\n"
        "  resize();\n"
        "  if (!debugStatusEnabled) statusEl.style.display = 'none';\n"
        "  window.__openclaw = { canvas, ctx, setDebugStatusEnabled, setStatus, renderHome };\n"
        "})();\n"
        "</script>\n",
        out);
}

static void write_document(FILE *out)
{
    write_head(out);
    fputs("  <body data-state=\"offline\">\n", out);
    fputs("    <canvas id=\"openclaw-canvas\"></canvas>\n", out);
    fputs(
        "    <div id=\"openclaw-home\">\n"
        "      <div class=\"shell\">\n",
        out);
    write_hero(out);
    write_agents_section(out);
    fputs("      </div>\n    </div>\n", out);
    write_status_panel(out);
    write_application_script(out);
    fputs("  </body>\n</html>\n", out);
}

int main(int argc, char **argv)
{
    FILE *out;

    if (argc != 2) {
        fprintf(stderr, "Usage: %s output.html\n", argv[0]);
        return EXIT_FAILURE;
    }

    out = fopen(argv[1], "wb");
    if (out == NULL) {
        perror(argv[1]);
        return EXIT_FAILURE;
    }

    write_document(out);

    if (fclose(out) != 0) {
        perror(argv[1]);
        return EXIT_FAILURE;
    }

    return EXIT_SUCCESS;
}
