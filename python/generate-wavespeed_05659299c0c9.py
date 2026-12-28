#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "e2dfa5dee7e86755485a3a4f60b467f473d3f885d2abe88b692950c1b5e3d361", "source_sha256": "3fed8b6be2b9b8639b55bcaf18c09c0395ac005ab02c27f2dff26ca20b5d5825", "target_language": "python"}
# generate-wavespeed.mjs — portiert nach python
# Quelle: javascript, Onboarding@main:scripts/generate-wavespeed.mjs
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

import base64
import json
import os
import re
import time
import urllib.error
import urllib.request
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
JOBS_PATH = (BASE_DIR / "../media-production/wavespeed-jobs.json").resolve()
RESULTS_PATH = (BASE_DIR / "../media-production/wavespeed-results.json").resolve()
RAW_DIR = (BASE_DIR / "../media-production/raw").resolve()
PUBLIC_DIR = (BASE_DIR / "../public/media").resolve()

SUBMIT_URL = "https://api.wavespeed.ai/api/v3/google/nano-banana-2/edit"
POLL_URL = "https://api.wavespeed.ai/api/v3/predictions/{request_id}/result"
MODEL = "google/nano-banana-2/edit"
PLANNED_COST_USD = 0.14


def http_request(url, method="GET", headers=None, payload=None):
    """Fuehrt eine HTTP-Anfrage aus und liefert (Status, Rohbytes)."""
    data = None
    request_headers = dict(headers or {})
    if payload is not None:
        data = json.dumps(payload).encode("utf-8")
        request_headers.setdefault("Content-Type", "application/json")
    request = urllib.request.Request(url, data=data, headers=request_headers, method=method)
    try:
        with urllib.request.urlopen(request) as response:
            return response.status, response.read()
    except urllib.error.HTTPError as error:
        return error.code, error.read()


def dig(value, *keys):
    """Entspricht optionaler Verkettung (a?.b?.[0])."""
    current = value
    for key in keys:
        if isinstance(current, dict):
            current = current.get(key)
        elif isinstance(current, list) and isinstance(key, int):
            current = current[key] if 0 <= key < len(current) else None
        else:
            return None
        if current is None:
            return None
    return current


def write_log(entries):
    RESULTS_PATH.write_text(json.dumps(entries, indent=2, ensure_ascii=False), encoding="utf-8")


def build_log_entry(job, request_id, output_name):
    return {
        "id": job["id"],
        "requestId": request_id,
        "model": MODEL,
        "resolution": "4k",
        "plannedCostUsd": PLANNED_COST_USD,
        "output": output_name,
    }


def main():
    key = os.environ.get("WAVESPEED_API_KEY")
    if not key:
        raise SystemExit("WAVESPEED_API_KEY fehlt.")

    jobs = json.loads(JOBS_PATH.read_text(encoding="utf-8"))
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    PUBLIC_DIR.mkdir(parents=True, exist_ok=True)

    try:
        log = json.loads(RESULTS_PATH.read_text(encoding="utf-8"))
    except OSError:
        log = []

    for job in jobs:
        raw_path = RAW_DIR / f"{job['id']}.png"
        target_path = PUBLIC_DIR / f"{job['output']}.png"
        already_generated = raw_path.exists()
        if already_generated:
            if not any(entry.get("id") == job["id"] for entry in log):
                log.append(build_log_entry(job, "completed-before-resume", target_path.name))
                write_log(log)
            print(f"Übersprungen: {job['id']} ist bereits vorhanden.")
            continue

        images = []
        for image in job["images"]:
            if re.match(r"^(?:https?:|data:)", image):
                images.append(image)
                continue
            image_bytes = (BASE_DIR / f"../{image}").resolve().read_bytes()
            images.append("data:image/png;base64," + base64.b64encode(image_bytes).decode("ascii"))

        payload = {
            "prompt": job["prompt"],
            "images": images,
            "aspect_ratio": job["aspectRatio"],
            "resolution": "4k",
            "output_format": "png",
            "enable_web_search": False,
            "enable_image_search": False,
            "enable_sync_mode": False,
            "enable_base64_output": False,
        }

        status, body = http_request(
            SUBMIT_URL,
            method="POST",
            headers={"Authorization": f"Bearer {key}", "Content-Type": "application/json"},
            payload=payload,
        )
        if not 200 <= status < 300:
            detail = body.decode("utf-8", "replace")
            raise RuntimeError(f"WaveSpeed submit fehlgeschlagen: {status} {detail}")

        submitted = json.loads(body.decode("utf-8"))
        request_id = dig(submitted, "data", "id")
        if request_id is None:
            request_id = dig(submitted, "id")

        result = None
        for _attempt in range(90):
            time.sleep(4)
            _poll_status, poll_body = http_request(
                POLL_URL.format(request_id=request_id),
                headers={"Authorization": f"Bearer {key}"},
            )
            result = json.loads(poll_body.decode("utf-8"))
            state = dig(result, "data", "status")
            if state == "completed":
                break
            if state == "failed":
                raise RuntimeError(f"WaveSpeed job fehlgeschlagen: {job['id']}")

        url = dig(result, "data", "outputs", 0)
        if not url:
            raise RuntimeError(f"Kein Output für {job['id']}")

        with urllib.request.urlopen(url) as response:
            content = response.read()
        raw_path.write_bytes(content)
        target_path.write_bytes(content)

        log.append(build_log_entry(job, request_id, target_path.name))
        write_log(log)
        print(f"Abgeschlossen: {job['id']}")

    write_log(log)
    print(f"WaveSpeed abgeschlossen: {len(log)} Assets, geplante Basiskosten ${len(log) * PLANNED_COST_USD:.2f}.")


if __name__ == "__main__":
    main()
