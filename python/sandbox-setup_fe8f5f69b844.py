#!/usr/bin/env python3.12
# abstraction-provenance: {"artifact_sha256": "0b0ee0bea757dad9aa3e75d5160d28834d4be8d429d22246a7c7e4494fd037b7", "source_sha256": "7b2c2cb6fd7efb0ae2db61fbe33805abf06e72ace6dee56ecc1c14b6e6bcf9cf", "target_language": "python"}
# sandbox-setup.sh — portiert nach python
# Quelle: shell, Onboarding@main:scripts/sandbox-setup.sh
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

"""
Provisioniert die Claude-Code-Sandbox (Remote-Umgebung) reproduzierbar:
  - Node-Dependencies (Frontend, npm)
  - Python-Dependencies (Backend inkl. pytest)
  - Medien-Tools: ffmpeg, ImageMagick, GIMP, Blender headless (apt) —
    Fehlschlag blockiert die Session nicht; --skip-heavy laesst GIMP/Blender aus
Idempotent: bereits Vorhandenes wird uebersprungen; der Container-Cache der
Umgebung macht die apt-Installation zum Einmal-Aufwand.
"""

import os
import sys
import subprocess
import tempfile
import shutil
from pathlib import Path
from typing import Optional

def log(msg: str) -> None:
    print(f"[sandbox-setup] {msg}", flush=True)

def run_cmd(cmd: list[str], check: bool = True, capture_output: bool = False) -> Optional[subprocess.CompletedProcess]:
    try:
        result = subprocess.run(cmd, check=check, capture_output=capture_output, text=True)
        return result
    except subprocess.CalledProcessError as e:
        if check:
            raise
        return None

def main() -> int:
    args = sys.argv[1:]
    skip_heavy = "--skip-heavy" in args

    # Change to project root
    script_dir = Path(__file__).resolve().parent
    os.chdir(script_dir.parent)

    log("Node-Dependencies (npm install) …")
    try:
        run_cmd(["npm", "install", "--no-audit", "--no-fund"], check=True)
    except subprocess.CalledProcessError:
        log("FEHLER: npm install fehlgeschlagen")
        return 1

    log("Python-Dependencies (backend/requirements-dev.txt) …")
    try:
        run_cmd(["pip3", "install", "--quiet", "-r", "backend/requirements-dev.txt"], check=True)
    except subprocess.CalledProcessError:
        log("FEHLER: pip install fehlgeschlagen")
        return 1

    apt_updated = False

    def apt_install(pkg: str, bin_name: str) -> None:
        nonlocal apt_updated
        try:
            result = run_cmd(["which", bin_name], check=False, capture_output=True)
            if result and result.returncode == 0:
                version_result = run_cmd([bin_name, "-version"], check=False, capture_output=True)
                version_line = version_result.stdout.strip().split('\n')[0] if version_result and version_result.stdout else "unknown"
                log(f"{pkg} bereits vorhanden ({version_line})")
                return
        except Exception:
            pass

        log(f"Installiere {pkg} …")
        if not apt_updated:
            try:
                run_cmd(["DEBIAN_FRONTEND=noninteractive", "apt-get", "update", "-qq"], check=True)
                apt_updated = True
            except subprocess.CalledProcessError:
                log(f"WARNUNG: apt-get update fehlgeschlagen — {pkg} wird nicht installiert")
                return

        try:
            run_cmd(["DEBIAN_FRONTEND=noninteractive", "apt-get", "install", "-y", "-qq", pkg], check=True, capture_output=True)
        except subprocess.CalledProcessError:
            log(f"WARNUNG: {pkg} konnte nicht installiert werden (Netzwerk-Policy?) — Medien-Schritte ggf. eingeschraenkt")

    apt_install("ffmpeg", "ffmpeg")
    apt_install("imagemagick", "convert")
    if not skip_heavy:
        apt_install("gimp", "gimp")
        apt_install("blender", "blender")

    # Visual QA: echtes Google Chrome (H.264/AAC-Codecs → Videos sichtbar; der
    # Playwright-Bundle-Chromium hat keine proprietären Codecs), Xvfb (headed-Läufe
    # für echte Web-Logins) und NSS-Tools, um die Proxy-CA in Chromes Trust-Store zu
    # importieren. Ohne all das: Videos schwarz bzw. TLS-Fehler beim externen Surfen.
    apt_install("xvfb", "Xvfb")
    apt_install("x11-utils", "xdpyinfo")
    apt_install("libnss3-tools", "certutil")

    # Install Google Chrome if not present
    if not shutil.which("google-chrome-stable"):
        log("Installiere Google Chrome Stable …")
        with tempfile.NamedTemporaryFile(suffix=".deb", delete=False) as tmpdeb:
            tmpdeb_path = tmpdeb.name
        try:
            # Download Chrome
            result = run_cmd([
                "curl", "-fsSL",
                "-o", tmpdeb_path,
                "https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb"
            ], check=False)
            if result and result.returncode == 0:
                try:
                    run_cmd(["DEBIAN_FRONTEND=noninteractive", "apt-get", "install", "-y", "-qq", tmpdeb_path], check=True, capture_output=True)
                    version_result = run_cmd(["google-chrome-stable", "--version"], check=False, capture_output=True)
                    version = version_result.stdout.strip() if version_result else "unknown"
                    log(f"Chrome installiert: {version}")
                except subprocess.CalledProcessError:
                    log("WARNUNG: Chrome-Installation fehlgeschlagen")
            else:
                log("WARNUNG: Chrome-Download fehlgeschlagen (Netzwerk-Policy?)")
        finally:
            try:
                os.unlink(tmpdeb_path)
            except OSError:
                pass

    # Proxy-CA in Chromes NSS-DB, damit externes HTTPS ohne Zertifikatsfehler läuft.
    if shutil.which("certutil"):
        home = os.environ.get("HOME", "/root")
        nssdb_path = os.path.join(home, ".pki", "nssdb")
        ca_bundle_path = "/root/.ccr/ca-bundle.crt"
        os.makedirs(nssdb_path, exist_ok=True)

        try:
            run_cmd(["certutil", "-d", f"sql:{nssdb_path}", "-N", "--empty-password"], check=False)
        except subprocess.CalledProcessError:
            pass

        try:
            list_result = run_cmd(["certutil", "-d", f"sql:{nssdb_path}", "-L"], check=False, capture_output=True)
            if list_result and "ccr-proxy-ca" not in list_result.stdout:
                if os.path.isfile(ca_bundle_path):
                    run_cmd([
                        "certutil", "-d", f"sql:{nssdb_path}",
                        "-A", "-t", "C,,", "-n", "ccr-proxy-ca",
                        "-i", ca_bundle_path
                    ], check=False)
                    log("Proxy-CA in Chrome-NSS-Store importiert")
        except subprocess.CalledProcessError:
            pass

    # Playwright-Node-Module ins Projekt verlinken (visual-qa.mjs / browser-session.mjs).
    node_modules_dir = Path("node_modules")
    if node_modules_dir.exists() and not (node_modules_dir / "playwright").exists():
        try:
            run_cmd(["npm", "install", "--no-audit", "--no-fund", "--no-save", "playwright"], check=True, capture_output=True)
            log("Playwright (Node) installiert")
        except subprocess.CalledProcessError:
            log("WARNUNG: Playwright-npm-Install fehlgeschlagen")

    # Git-Push-Weg: Der Session-Git-Proxy (origin) ist read-only. Pushes laufen
    # direkt zu github.com mit dem Nutzer-PAT (GH_ACCESS_TOKEN aus Umgebungs-Env
    # oder .env, geliefert vom Credential-Helper — kein Secret in der Git-Config).
    try:
        run_cmd(["git", "rev-parse", "--is-inside-work-tree"], check=True, capture_output=True)
        # Set credential helper
        current_dir = os.getcwd()
        helper_script = os.path.join(current_dir, ".claude", "git-credential-pat.sh")
        run_cmd(["git", "config", "credential.https://x-access-token@github.com.helper", f"!{helper_script}"], check=False)
        # Set push URL
        run_cmd(["git", "remote", "set-url", "--push", "origin", "https://x-access-token@github.com/KikiKari/Onboarding.git"], check=False)
        log("Git-Push-Route: direkt zu github.com (PAT via Credential-Helper)")
    except subprocess.CalledProcessError:
        pass

    # Docker-Daemon fuer Dev-Compose-Verifikation in der Sandbox.
    # Docker-Hub-Blobs (cloudfront.docker.com) sind von der Netz-Policy blockiert —
    # mirror.gcr.io liefert die Library-Images. Container brauchen zusaetzlich die
    # Proxy-CA (siehe docker-compose.sandbox.yml).
    if shutil.which("dockerd"):
        try:
            run_cmd(["docker", "info"], check=True, capture_output=True)
        except subprocess.CalledProcessError:
            log("Starte Docker-Daemon (Registry-Mirror: mirror.gcr.io) …")
            docker_config_dir = Path("/etc/docker")
            docker_config_dir.mkdir(parents=True, exist_ok=True)
            daemon_json_path = docker_config_dir / "daemon.json"
            if not daemon_json_path.exists():
                daemon_json_path.write_text('{"registry-mirrors":["https://mirror.gcr.io"]}\n')

            # Start dockerd in background
            with open("/tmp/dockerd.log", "w") as log_file:
                subprocess.Popen(["dockerd"], stdout=log_file, stderr=subprocess.STDOUT)

            # Wait for daemon to start
            for _ in range(15):
                try:
                    run_cmd(["docker", "info"], check=True, capture_output=True)
                    log("Docker-Daemon laeuft")
                    break
                except subprocess.CalledProcessError:
                    import time
                    time.sleep(1)
            else:
                log("WARNUNG: Docker-Daemon nicht gestartet")

    log("Fertig. Versionen:")
    try:
        node_version = run_cmd(["node", "--version"], check=False, capture_output=True)
        if node_version:
            log(f"node {node_version.stdout.strip()}")
    except Exception:
        pass

    try:
        python_version = run_cmd(["python3", "--version"], check=False, capture_output=True)
        if python_version:
            log(python_version.stdout.strip())
    except Exception:
        pass

    for bin_name, cmd in [("ffmpeg", "ffmpeg"), ("convert", "convert"), ("gimp", "gimp"), ("blender", "blender")]:
        if shutil.which(bin_name):
            try:
                version_result = run_cmd([cmd, "--version" if bin_name == "ffmpeg" else "-version"], check=False, capture_output=True)
                if version_result and version_result.stdout:
                    lines = version_result.stdout.strip().split('\n')
                    log(lines[0])
            except Exception:
                pass

    return 0

if __name__ == "__main__":
    sys.exit(main())
