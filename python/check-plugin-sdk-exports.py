#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "a59680d9c6190605808c8b40c11c23b1eb7fb651f793568f6c37eb7362ec3285", "source_sha256": "0c549653d85cf2b19a726227a8686244710c20aeda9967f5647915667bbe0712", "target_language": "python"}
# check-plugin-sdk-exports.mjs — portiert nach python
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-exports.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

"""
Verifies that the root plugin-sdk runtime surface is present in the compiled
dist output.

Run after `pnpm build` to catch missing root exports or leaked repo-only type
aliases before release.
"""

import os
import sys
import re
from pathlib import Path

# Get the directory of this script
script_dir = Path(__file__).parent
dist_file = script_dir.parent / "dist" / "plugin-sdk" / "index.js"

if not dist_file.exists():
    print("ERROR: dist/plugin-sdk/index.js not found. Run `pnpm build` first.")
    sys.exit(1)

# Read the content of the dist file
content = dist_file.read_text(encoding="utf-8")

# Extract the final export statement from the compiled output.
# tsdown/rolldown emits a single `export { ... }` at the end of the file.
export_match = re.search(r'export\s*\{([^}]+)\}\s*;?\s*$', content)
if not export_match:
    print("ERROR: Could not find export statement in dist/plugin-sdk/index.js")
    sys.exit(1)

# Parse exported names, handling `foo as bar` aliases
exported_names = []
for s in export_match.group(1).split(","):
    # Handle `foo as bar` aliases — the exported name is the `bar` part
    parts = re.split(r'\s+as\s+', s.strip())
    if parts and parts[-1].strip():
        exported_names.append(parts[-1].strip())

export_set = set(exported_names)

required_runtime_shim_entries = ["compat.js", "root-alias.cjs"]

# The root plugin-sdk entry intentionally stays tiny. Keep this list aligned
# with src/plugin-sdk/index.ts runtime exports.
required_exports = [
    "emptyPluginConfigSchema",
    "onDiagnosticEvent",
    "registerContextEngine",
    "delegateCompactionToRuntime",
]

missing = 0
for name in required_exports:
    if name not in export_set:
        print(f"MISSING EXPORT: {name}")
        missing += 1

# Load pluginSdkSubpaths from lib/plugin-sdk-entries.py (assuming it's been converted)
plugin_sdk_entries_path = script_dir / "lib" / "plugin-sdk-entries.py"
if not plugin_sdk_entries_path.exists():
    print("ERROR: lib/plugin-sdk-entries.py not found.")
    sys.exit(1)

# Import the pluginSdkSubpaths variable
import importlib.util
spec = importlib.util.spec_from_file_location("plugin_sdk_entries", plugin_sdk_entries_path)
plugin_sdk_entries_module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(plugin_sdk_entries_module)
plugin_sdk_subpaths = plugin_sdk_entries_module.pluginSdkSubpaths

for entry in plugin_sdk_subpaths:
    js_path = script_dir.parent / "dist" / "plugin-sdk" / f"{entry}.js"
    dts_path = script_dir.parent / "dist" / "plugin-sdk" / f"{entry}.d.ts"
    if not js_path.exists():
        print(f"MISSING SUBPATH JS: dist/plugin-sdk/{entry}.js")
        missing += 1
    if not dts_path.exists():
        print(f"MISSING SUBPATH DTS: dist/plugin-sdk/{entry}.d.ts")
        missing += 1

for entry in required_runtime_shim_entries:
    shim_path = script_dir.parent / "dist" / "plugin-sdk" / entry
    if not shim_path.exists():
        print(f"MISSING RUNTIME SHIM: dist/plugin-sdk/{entry}")
        missing += 1

if missing > 0:
    print(f"\nERROR: {missing} required plugin-sdk artifact(s) missing (named exports or subpath files).")
    print("This will break published plugin-sdk artifacts.")
    print("Check src/plugin-sdk/index.ts, generated d.ts rewrites, subpath entries, and rebuild.")
    sys.exit(1)

print(f"OK: All {len(required_exports)} required plugin-sdk exports verified.")
