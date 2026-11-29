#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "d37a1cb3ae71e73a61bd2b8242bd8bd1a8436f920c1c4645491cefa703480619", "source_sha256": "a2bb6cadad0221dc458ec39d8757c24436eae2b030a5fe4dab46372ffa53b9fb", "target_language": "python"}
# check-test-helper-extension-import-boundary.mjs — portiert nach python
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-test-helper-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

import argparse
import json
import os
import sys
from pathlib import Path

# Import required modules (these would need to be implemented or replaced with Python equivalents)
# For TypeScript AST parsing, you might use a library like 'tree-sitter' or custom bindings
# For now, we'll assume these utilities exist in a Python module called 'ts_guard_utils'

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

# Determine repository root
repo_root = Path(__file__).resolve().parent.parent
scan_roots = resolve_source_roots(repo_root, ["test/helpers"])
cached_inventory_promise = None


def compare_entries(left, right):
    """Compare two inventory entries for sorting."""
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


def classify_resolved_extension_reason(kind):
    """Classify the reason for importing based on the import kind."""
    if kind == "export":
        verb = "re-exports"
    elif kind == "dynamic-import":
        verb = "dynamically imports"
    else:
        verb = "imports"
    
    return f"{verb} bundled plugin file from test helper boundary"


def scan_import_boundary_violations(source_file, file_path):
    """
    Scan for import boundary violations in a source file.
    
    Args:
        source_file: Parsed TypeScript source file
        file_path: Path to the source file
        
    Returns:
        List of violation entries
    """
    entries = []
    relative_file = normalize_repo_path(repo_root, file_path)
    
    def visitor_callback(specifier_info):
        kind = specifier_info["kind"]
        specifier = specifier_info["specifier"]
        specifier_node = specifier_info["specifier_node"]
        
        resolved_path = resolve_repo_specifier(repo_root, specifier, file_path)
        if not resolved_path or not resolved_path.startswith(BUNDLED_PLUGIN_PATH_PREFIX):
            return
            
        entries.append({
            "file": relative_file,
            "line": to_line(source_file, specifier_node),
            "kind": kind,
            "specifier": specifier,
            "resolvedPath": resolved_path,
            "reason": classify_resolved_extension_reason(kind)
        })
    
    visit_module_specifiers(source_file, visitor_callback)
    return entries


async def collect_test_helper_extension_import_boundary_inventory():
    """
    Collect inventory of test helper extension import boundary violations.
    
    Returns:
        List of inventory entries sorted by file, line, kind, specifier, and reason
    """
    global cached_inventory_promise
    
    if cached_inventory_promise is not None:
        return cached_inventory_promise
    
    try:
        # Collect all TypeScript files from scan roots
        files = await collect_type_script_files_from_roots(scan_roots)
        files.sort(key=lambda f: normalize_repo_path(repo_root, f))
        
        # Collect inventory using the generic collector
        inventory = await collect_type_script_inventory({
            "files": files,
            "compare_entries": compare_entries,
            "collect_entries": scan_import_boundary_violations
        })
        
        cached_inventory_promise = inventory
        return inventory
    except Exception as error:
        cached_inventory_promise = None
        raise error


def format_inventory_human(inventory):
    """
    Format inventory for human-readable output.
    
    Args:
        inventory: List of inventory entries
        
    Returns:
        Formatted string representation
    """
    if len(inventory) == 0:
        return ("Rule: test/helpers/** must not import bundled plugin files directly\n"
                "No test-helper import boundary violations found.")
    
    lines = [
        "Rule: test/helpers/** must not import bundled plugin files directly",
        "Test-helper extension import boundary inventory:"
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


async def main(argv=None, io=None):
    """
    Main function to execute the script.
    
    Args:
        argv: Command-line arguments (default: sys.argv[1:])
        io: IO streams dictionary (default: uses sys.stdout/sys.stderr)
        
    Returns:
        Exit code (0 for success, 1 for violations found)
    """
    if argv is None:
        argv = sys.argv[1:]
        
    if io is None:
        io = {"stdout": sys.stdout, "stderr": sys.stderr}
    
    parser = argparse.ArgumentParser()
    parser.add_argument("--json", action="store_true", help="Output in JSON format")
    args = parser.parse_args(argv)
    
    try:
        inventory = await collect_test_helper_extension_import_boundary_inventory()
        
        if args.json:
            write_line(io["stdout"], json.dumps(inventory, indent=2))
        else:
            write_line(io["stdout"], format_inventory_human(inventory))
            status = "Boundary is clean." if len(inventory) == 0 else "Boundary has violations."
            write_line(io["stdout"], status)
            
        return 0 if len(inventory) == 0 else 1
    except Exception as error:
        write_line(io["stderr"], f"Error collecting inventory: {error}")
        return 1


if __name__ == "__main__":
    import asyncio
    exit_code = asyncio.run(main())
    sys.exit(exit_code)
