#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "07c6595e4e53cdfdba8a549ab1260e87acfa29f77a85ed3a852e832322d8fcb8", "source_sha256": "01865e120d0e52b50fea21a5f976ac63af413e6829f861a5d31d7898bd4dbaf4", "target_language": "python"}
# optimize-media.mjs — portiert nach python
# Quelle: javascript, Onboarding@main:scripts/optimize-media.mjs
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

from pathlib import Path
from PIL import Image

try:
    import pillow_avif  # noqa: F401
except ImportError:
    pass

directory = Path(__file__).resolve().parent.parent / "public" / "media"

for file in directory.iterdir():
    if not file.name.endswith(".png"):
        continue
    stem = file.stem
    with Image.open(file) as source_img:
        if source_img.mode in ("RGBA", "LA") or (source_img.mode == "P" and "transparency" in source_img.info):
            img = source_img.convert("RGBA")
        else:
            img = source_img.convert("RGB")
        img.save(directory / f"{stem}.webp", format="WEBP", quality=84)
        img.save(directory / f"{stem}.avif", format="AVIF", quality=58)
        img.close()

print("WebP- und AVIF-Derivate erzeugt.")
