#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "04d5f798b410d7e9bcdd96163d58138244c3b612f27f6475cbf4d916cdbf0dc1", "source_sha256": "35c6a650bdc5195a41139262f744b408f233414f4d7c10d1f8e5c64246f71695", "target_language": "python"}
# sandbox-vpn.sh — portiert nach python
# Quelle: shell, Onboarding@main:scripts/sandbox-vpn.sh
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

# Bringt die Sandbox reproduzierbar in das Tailscale-Tailnet des Nutzers —
# als Brücke am Agent-MITM-Proxy vorbei (sauberer Egress via SOCKS5) und mit
# Tailscale-SSH, damit die eigenen Geräte des Nutzers in die Sandbox kommen.
#
# Nutzt den WIEDERVERWENDBAREN Auth-Key aus der .env (nichts committet).
# userspace-networking: verändert NICHT die Host-Routen/den Agent-Proxy dieser
# Session; stellt einen SOCKS5-Proxy auf localhost:1055 bereit.
#
# Aufruf: scripts/sandbox-vpn.sh   (idempotent; No-op ohne Auth-Key/tailscale)

import os
import re
import shutil
import subprocess
import sys
import time


def log(msg):
    print(f"[sandbox-vpn] {msg}", flush=True)


def run(args, **kwargs):
    try:
        return subprocess.run(args, **kwargs)
    except FileNotFoundError:
        class Result:
            returncode = 127
            stdout = "" if kwargs.get("text") else b""
            stderr = "" if kwargs.get("text") else b""

        return Result()


def main():
    try:
        os.chdir(os.path.join(os.path.dirname(sys.argv[0]), ".."))
    except OSError:
        pass

    key = ""
    if os.path.isfile(".env"):
        with open(".env", "r", encoding="utf-8", errors="replace") as f:
            content = f.read()
        match = re.search(r'^TAILSCALE_AUTH_KEY="(.*)"', content, re.MULTILINE)
        if match:
            key = match.group(1)

    if not key:
        log("kein TAILSCALE_AUTH_KEY in .env — überspringe VPN")
        return 0

    if shutil.which("tailscale") is None:
        log("installiere Tailscale …")
        result = run(
            ["bash", "-c", "set -o pipefail; curl -fsSL https://tailscale.com/install.sh | sh"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        if result.returncode != 0:
            log("WARNUNG: Tailscale-Install fehlgeschlagen")
            return 0

    if run(
        ["tailscale", "status"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    ).returncode != 0:
        log("starte tailscaled (userspace, SOCKS5 localhost:1055) …")
        try:
            os.makedirs("/var/lib/tailscale", exist_ok=True)
        except OSError:
            pass
        try:
            with open("/tmp/tailscaled.log", "wb") as logfile:
                subprocess.Popen(
                    [
                        "tailscaled",
                        "--tun=userspace-networking",
                        "--socks5-server=localhost:1055",
                        "--outbound-http-proxy-listen=localhost:1056",
                        "--statedir=/var/lib/tailscale",
                    ],
                    stdout=logfile,
                    stderr=subprocess.STDOUT,
                    start_new_session=True,
                )
        except OSError:
            pass
        time.sleep(4)

    status = run(
        ["tailscale", "status"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
    )
    if "claude-sandbox" not in (status.stdout or ""):
        log("tailscale up (hostname=claude-sandbox, --ssh) …")
        result = run(
            [
                "tailscale",
                "up",
                f"--authkey={key}",
                "--hostname=claude-sandbox",
                "--ssh",
                "--accept-routes",
            ],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        if result.returncode != 0:
            log("WARNUNG: tailscale up fehlgeschlagen")
    else:
        run(
            ["tailscale", "set", "--ssh"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )

    if run(
        ["tailscale", "status"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    ).returncode == 0:
        ip_result = run(
            ["tailscale", "ip", "-4"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
        )
        lines = (ip_result.stdout or "").splitlines()
        ip = lines[0] if lines else ""
        log(f"im Tailnet: claude-sandbox {ip or '?'} · SSH aktiv · SOCKS5 localhost:1055")

    return 0


if __name__ == "__main__":
    sys.exit(main())
