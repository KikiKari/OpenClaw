#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "84895e5ce18d95cc6f73728fa17a1067d8eb616085217aa417c87c28c40541ab", "source_sha256": "43893da7a369d263cc790a04340e3ed1d70cb88ee6d81cdd172ddcdedb8ac1d2", "target_language": "python"}
# check-src-extension-import-boundary.mjs — portiert nach python
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-src-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

import argparse
import asyncio
import json
import os
import sys
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

# Import local modules (assuming they are available as Python modules)
try:
    from lib.bundled_plugin_paths import BUNDLED_PLUGIN_PATH_PREFIX
    from lib.guard_inventory_utils import (
        collect_type_script_inventory,
        normalize_repo_path,
        resolve_repo_specifier,
        visit_module_specifiers,
        write_line
    )
    from lib.ts_guard_utils import (
        collect_type_script_files_from_roots,
        resolve_source_roots,
        to_line
    )
except ImportError as e:
    print(f"Error importing required modules: {e}", file=sys.stderr)
    sys.exit(1)

# Resolve repository root
repo_root = str(Path(__file__).resolve().parent.parent)
scan_roots = resolve_source_roots(repo_root, ["src"])
cached_inventory_promise: Optional[asyncio.Future] = None


def compare_entries(left: Dict[str, Any], right: Dict[str, Any]) -> int:
    file_cmp = (left["file"] > right["file"]) - (left["file"] < right["file"])
    if file_cmp != 0:
        return file_cmp
    
    line_cmp = left["line"] - right["line"]
    if line_cmp != 0:
        return line_cmp
        
    kind_cmp = (left["kind"] > right["kind"]) - (left["kind"] < right["kind"])
    if kind_cmp != 0:
        return kind_cmp
        
    specifier_cmp = (left["specifier"] > right["specifier"]) - (left["specifier"] < right["specifier"])
    if specifier_cmp != 0:
        return specifier_cmp
        
    return (left["reason"] > right["reason"]) - (left["reason"] < right["reason"])


def classify_resolved_extension_reason(kind: str) -> str:
    if kind == "export":
        verb = "re-exports"
    elif kind == "dynamic-import":
        verb = "dynamically imports"
    else:
        verb = "imports"
    return f"{verb} bundled plugin file from src boundary"


def should_skip_file(file_path: str) -> bool:
    relative_file = normalize_repo_path(repo_root, file_path)
    return (
        relative_file.endswith(".test.ts") or
        relative_file.endswith(".test.tsx") or
        relative_file.endswith(".e2e.test.ts") or
        relative_file.endswith(".e2e.test.tsx")
    )


def should_parse_source(source: str) -> bool:
    return BUNDLED_PLUGIN_PATH_PREFIX in source


def scan_import_boundary_violations(source_file: Any, file_path: str) -> List[Dict[str, Any]]:
    entries = []
    relative_file = normalize_repo_path(repo_root, file_path)
    
    def visitor(specifier_data: Dict[str, Any]) -> None:
        kind = specifier_data["kind"]
        specifier = specifier_data["specifier"]
        specifier_node = specifier_data["specifier_node"]
        
        resolved_path = resolve_repo_specifier(repo_root, specifier, file_path)
        if not resolved_path or not resolved_path.startswith(BUNDLED_PLUGIN_PATH_PREFIX):
            return
            
        entries.append({
            "file": relative_file,
            "line": to_line(source_file, specifier_node),
            "kind": kind,
            "specifier": specifier,
            "resolvedPath": resolved_path,
            "reason": classify_resolved_extension_reason(kind),
        })
    
    visit_module_specifiers(source_file, visitor)
    return entries


async def collect_src_extension_import_boundary_inventory() -> List[Dict[str, Any]]:
    global cached_inventory_promise
    
    if cached_inventory_promise:
        return await cached_inventory_promise

    async def inventory_task():
        files = await collect_type_script_files_from_roots(scan_roots)
        filtered_files = [f for f in files if not should_skip_file(f)]
        
        # Sort files by normalized repo path
        def sort_key(file_path):
            return normalize_repo_path(repo_root, file_path)
        
        sorted_files = sorted(filtered_files, key=sort_key)
        
        return await collect_type_script_inventory({
            "files": sorted_files,
            "compare_entries": compare_entries,
            "collect_entries": scan_import_boundary_violations,
            "should_parse_source": should_parse_source,
        })

    cached_inventory_promise = asyncio.create_task(inventory_task())
    
    try:
        return await cached_inventory_promise
    except Exception as error:
        cached_inventory_promise = None
        raise error


def format_inventory_human(inventory: List[Dict[str, Any]]) -> str:
    if len(inventory) == 0:
        return "Rule: production src/** must not import bundled plugin files\nNo src import boundary violations found."

    lines = [
        "Rule: production src/** must not import bundled plugin files",
        "Src extension import boundary inventory:",
    ]
    active_file = ""
    
    for entry in inventory:
        if entry["file"] != active_file:
            active_file = entry["file"]
            lines.append(active_file)
            
        lines.append(f"  - line {entry['line']} [{entry['kind']}] {entry['reason']}")
        lines.append(f"    specifier: {entry['specifier']}")
        lines.append(f"    resolved: {entry['resolvedPath']}")
        
    return "\n".join(lines)


async def main(argv: Optional[List[str]] = None, io: Optional[Dict[str, Any]] = None) -> int:
    if argv is None:
        argv = sys.argv[1:]
        
    if io is None:
        streams = {"stdout": sys.stdout, "stderr": sys.stderr}
    else:
        streams = io
        
    json_flag = "--json" in argv
    
    try:
        inventory = await collect_src_extension_import_boundary_inventory()
    except Exception as e:
        print(f"Error collecting inventory: {e}", file=streams["stderr"])
        return 1

    if json_flag:
        write_line(streams["stdout"], json.dumps(inventory, indent=2))
    else:
        write_line(streams["stdout"], format_inventory_human(inventory))
        status_msg = "Boundary is clean." if len(inventory) == 0 else "Boundary has violations."
        write_line(streams["stdout"], status_msg)

    return 0 if len(inventory) == 0 else 1


if __name__ == "__main__":
    # Run the async main function
    result = asyncio.run(main())
    sys.exit(result)
