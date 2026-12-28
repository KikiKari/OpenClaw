#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "a67239a7152325a54bc491cf2f8852d5768eb65e17ee91dcd01bf71dad9ac28d", "source_sha256": "acf29634657ddc4b0dd7488e70f24c496bf7bd82883eecf4ebbed3a1486457cd", "target_language": "python"}
# browser-session.mjs — portiert nach python
# Quelle: javascript, Onboarding@main:scripts/browser-session.mjs
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

"""Persistente Browser-Sitzung der Sandbox.

Zweck: Plattformen ohne (nutzbare) API — WaveSpeed-Konsole, Perplexity,
Canva, Stock-Portale — erfordern einen echten Web-Login. Diese Sitzung
speichert Cookies/LocalStorage DAUERHAFT in einem user-data-dir, akzeptiert
Cookie-Banner automatisch und bleibt über Skript-Läufe hinweg angemeldet.

Profil-Verzeichnis: <repo>/.browser-profile (gitignored — enthält Secrets).

Nutzung (immer unter Xvfb, damit echtes Chrome mit Codecs läuft):
  xvfb-run -a python3 scripts/browser-session.py open <URL>          # öffnen, Cookies akzeptieren, Screenshot
  xvfb-run -a python3 scripts/browser-session.py login <URL> [--user-field ..] [--pass-field ..] [--env-user X] [--env-pass Y]
  xvfb-run -a python3 scripts/browser-session.py shot <URL> [--out file.png] [--wait ms] [--full]
  xvfb-run -a python3 scripts/browser-session.py state                 # gespeicherte Cookies auflisten (Domains)

Die Sitzung wird NICHT geschlossen-und-verworfen: das Profil bleibt auf Platte.
"""
import os
import re
import sys
import time
from pathlib import Path

from playwright.sync_api import sync_playwright

REPO = Path(__file__).resolve().parent.parent
PROFILE = Path(os.environ.get("BROWSER_PROFILE_DIR") or REPO / ".browser-profile")
CHROME = next(
    (p for p in ("/usr/bin/google-chrome-stable", "/usr/bin/google-chrome") if Path(p).exists()),
    None,
)

argv = sys.argv[1:]
cmd = argv[0] if len(argv) > 0 else None
target = argv[1] if len(argv) > 1 else None
rest = argv[2:]


def flag(name: str, default: str) -> str:
    """Wert eines --flags aus rest lesen (analog JS: --name wert)."""
    key = f"--{name}"
    if key in rest:
        i = rest.index(key)
        if i + 1 < len(rest) and rest[i + 1]:
            return rest[i + 1]
    return default


def has(name: str) -> bool:
    return f"--{name}" in rest


def load_env() -> dict:
    """.env laden (nur für login-Credentials; nichts wird geloggt)."""
    f = REPO / ".env"
    if not f.exists():
        return {}
    out = {}
    pattern = re.compile(r'^\s*([A-Z0-9_]+)\s*=\s*"?([^"]*)"?\s*$')
    for line in f.read_text(encoding="utf-8").split("\n"):
        m = pattern.match(line)
        if m:
            out[m.group(1)] = m.group(2)
    return out


def accept_cookies(page) -> str | None:
    """Häufige Cookie-Consent-Buttons klicken (mehrsprachig, best effort)."""
    labels = [
        "Accept all", "Accept All", "Alle akzeptieren", "Accept all cookies",
        "Alle Cookies akzeptieren", "I agree", "Ich stimme zu", "Zustimmen",
        "Allow all", "Akzeptieren", "Accept", "Got it", "Agree",
    ]
    for name in labels:
        try:
            btn = page.get_by_role("button", name=name).first
            if btn.is_visible(timeout=800):
                btn.click(timeout=1500)
                return name
        except Exception:
            pass  # weiter
    # Generische Consent-IDs
    for sel in ["#onetrust-accept-btn-handler", "[aria-label*='accept' i]", "button[title*='accept' i]"]:
        try:
            el = page.locator(sel).first
            if el.is_visible(timeout=500):
                el.click(timeout=1500)
                return sel
        except Exception:
            pass  # weiter
    return None


PROFILE.mkdir(parents=True, exist_ok=True)

# Sandbox-Egress läuft über den Agent-Proxy (MITM mit CA in /root/.ccr).
# Chrome muss den Proxy nutzen; die CA ist zuvor via certutil in ~/.pki/nssdb
# importiert (siehe docs/VISUAL_QA.md), damit TLS ohne Fehler verifiziert.
# --socks <server>: leitet den Browser über einen SOCKS5-Proxy (z. B. den
# Tailscale-Userspace-Proxy localhost:1055) — sauberer Egress am Agent-MITM-
# Proxy vorbei, nötig für github.com/Codespaces. Sonst der Agent-HTTPS-Proxy.
SOCKS = flag("socks", "")
PROXY = f"socks5://{SOCKS}" if SOCKS else (
    os.environ.get("HTTPS_PROXY") or os.environ.get("https_proxy") or ""
)

with sync_playwright() as pw:
    ctx = pw.chromium.launch_persistent_context(
        str(PROFILE),
        headless=False,
        executable_path=CHROME,
        viewport={"width": 1440, "height": 900},
        accept_downloads=True,
        # --insecure: akzeptiert das re-signierte Zertifikat des eigenen Agent-MITM-
        # Proxys (z. B. HSTS-Hosts wie github.com, wo der NSS-Trust im persistenten
        # Kontext nicht greift). Nur für den bekannten Sandbox-Proxy gedacht.
        ignore_https_errors=has("insecure"),
        # Playwright verwaltet den Proxy zuverlässiger als das rohe --proxy-server-Arg;
        # bypass für loopback (Dev-Server) und interne Hosts.
        proxy=(
            {"server": PROXY, "bypass": "localhost,127.0.0.1,::1"} if PROXY else None
        ),
        args=[
            "--no-sandbox",
            "--autoplay-policy=no-user-gesture-required",
            "--disable-blink-features=AutomationControlled",
            # Der Agent-MITM-Proxy resettet TLS-1.3-Handshakes (Chrome/BoringSSL) —
            # TLS 1.2 max lässt den re-terminierten Tunnel durch. curl/OpenSSL wäre
            # nicht betroffen, Chrome schon. Ohne das: ERR_CONNECTION_RESET extern.
            *(["--ssl-version-max=tls1.2"] if PROXY else []),
        ],
    )

    page = ctx.pages[0] if ctx.pages else ctx.new_page()

    try:
        if cmd == "state":
            cookies = ctx.cookies()
            domains = sorted({c["domain"] for c in cookies})
            print(f"Profil: {PROFILE}")
            print(f"{len(cookies)} Cookies über {len(domains)} Domains:")
            for d in domains:
                print("  " + d)
        elif cmd in ("open", "shot"):
            if not target:
                raise SystemExit("URL fehlt")
            page.goto(target, wait_until="domcontentloaded", timeout=60000)
            page.wait_for_timeout(int(flag("wait", "2500")))
            accepted = accept_cookies(page)
            if accepted:
                print(f"Cookie-Consent bestätigt via: {accepted}")
            page.wait_for_timeout(1000)
            out = flag("out", f"/tmp/browser-{int(time.time() * 1000)}.png")
            page.screenshot(path=out, full_page=has("full"))
            print(f"Screenshot: {out}")
            print(f"URL final: {page.url}")
        elif cmd == "login":
            if not target:
                raise SystemExit("URL fehlt")
            env = load_env()
            user = env.get(flag("env-user", ""), "") or flag("user", "")
            password = env.get(flag("env-pass", ""), "") or flag("pass", "")
            page.goto(target, wait_until="domcontentloaded", timeout=60000)
            page.wait_for_timeout(2500)
            accept_cookies(page)
            if user:
                uf = flag(
                    "user-field",
                    "input[type=email], input[name=email], input[name=username], input[id*=email i]",
                )
                page.locator(uf).first.fill(user, timeout=8000)
            if password:
                pf = flag("pass-field", "input[type=password]")
                page.locator(pf).first.fill(password, timeout=8000)
            out = flag("out", f"/tmp/login-{int(time.time() * 1000)}.png")
            page.screenshot(path=out)
            print(
                f"Login-Formular ausgefüllt (user={'gesetzt' if user else '-'}, "
                f"pass={'gesetzt' if password else '-'}). Screenshot: {out}"
            )
            print("Absenden bewusst NICHT automatisch — nächster Schritt nach Sichtprüfung.")
        else:
            print("Befehle: open <URL> | shot <URL> | login <URL> | state")
    finally:
        ctx.close()  # Profil (Cookies) bleibt auf Platte erhalten
