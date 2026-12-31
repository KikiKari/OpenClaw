# abstraction-provenance: {"artifact_sha256": "151dcbf019018f9f7430f8594a45c0ab3db72c840a01618cc9c04678509a3355", "source_sha256": "772ccf243e38e74e8ff1dae4c030baec55ac363b783f983ab79831585dbefe61", "target_language": "python"}
# vitest.extension-diffs-paths.mjs — portiert nach python
# Quelle: javascript, Manager: vitest.extension-diffs-paths.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

diffs_extension_paths.py
diffs_extension_test_roots = ["extensions/diffs"]

def is_diffs_extension_root(root: str) -> bool:
    """Prüft, ob ein gegebenes Verzeichnis ein Diffs-Erweiterungs-Test-Root ist."""
    return root in diffs_extension_test_roots
