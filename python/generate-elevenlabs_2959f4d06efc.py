#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "fd57fb749ed9f9c264958e5209ebc1ba74c08edffb0d3a4e60d796bc9dad7520", "source_sha256": "4112b3dbe78c8a495b73f6feaebe05ada553911d2e25f6bd1e2e4d704a6ac1b6", "target_language": "python"}
# generate-elevenlabs.mjs — portiert nach python
# Quelle: javascript, Onboarding@main:scripts/generate-elevenlabs.mjs
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

import json
import os
from pathlib import Path
from urllib.error import HTTPError
from urllib.request import Request, urlopen

key = os.environ.get("ELEVENLABS_API_KEY")
voice_id = os.environ.get("ELEVENLABS_VOICE_ID") or "JBFqnCBsd6RMkjVDRZzb"
if not key:
    raise RuntimeError("ELEVENLABS_API_KEY fehlt.")

text = "Neun Projekte. Zwei Plattformen. Ein Ort, an dem Ideen verbunden und weiterentwickelt werden."

body = json.dumps({
    "text": text,
    "model_id": "eleven_multilingual_v2",
    "voice_settings": {
        "stability": 0.58,
        "similarity_boost": 0.72,
        "style": 0.18,
        "use_speaker_boost": True,
    },
}).encode("utf-8")

request = Request(
    f"https://api.elevenlabs.io/v1/text-to-speech/{voice_id}?output_format=mp3_44100_128",
    data=body,
    headers={
        "xi-api-key": key,
        "Content-Type": "application/json",
    },
    method="POST",
)

try:
    with urlopen(request) as response:
        audio = response.read()
except HTTPError as error:
    raise RuntimeError(f"ElevenLabs fehlgeschlagen: {error.code}")

base = Path(__file__).resolve().parent
public_audio = base.parent / "public" / "audio"
media_production = base.parent / "media-production"

public_audio.mkdir(parents=True, exist_ok=True)
(public_audio / "project-narration.mp3").write_bytes(audio)
(media_production / "elevenlabs-result.json").write_text(
    json.dumps({
        "model": "eleven_multilingual_v2",
        "voiceId": voice_id,
        "characters": len(text),
        "text": text,
        "output": "public/audio/project-narration.mp3",
    }, indent=2),
    encoding="utf-8",
)

print(f"ElevenLabs abgeschlossen: {len(text)} Zeichen.")
