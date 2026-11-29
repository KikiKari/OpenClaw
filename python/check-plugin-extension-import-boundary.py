#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "257613e1fecbfe4af0a01f829dbe29608e2c8c656315b752e7fc3600c6f1cca9", "source_sha256": "d9b4e806d025bc9d96c1d35eaaa712797b2788ab6927208d35b4aae6eb4ee453", "target_language": "python"}
# check-plugin-extension-import-boundary.mjs — portiert nach python
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

import asyncio
import json
import os
import re
import sys
from pathlib import Path
from typing import Any, Dict, List, Tuple, Union

# Constants
BUNDLED_PLUGIN_PATH_PREFIX = "src/plugins/"

def normalize_repo_path(repo_root: str, file_path: str) -> str:
    """Convert absolute path to repo-relative path"""
    return os.path.relpath(file_path, repo_root).replace("\\", "/")

def resolve_repo_specifier(repo_root: str, specifier: str, file_path: str) -> str:
    """Resolve a module specifier to a repo-relative path"""
    if specifier.startswith("."):
        # Relative import
        base_dir = os.path.dirname(file_path)
        resolved = os.path.normpath(os.path.join(base_dir, specifier))
        return normalize_repo_path(repo_root, resolved)
    elif specifier.startswith(BUNDLED_PLUGIN_PATH_PREFIX):
        # Already a bundled plugin path
        return specifier
    else:
        # Other absolute import - we don't handle these
        return ""

def to_line(source_file_text: str, pos: int) -> int:
    """Convert character position to line number"""
    return source_file_text[:pos].count('\n') + 1

def visit_module_specifiers(source_file_text: str, callback):
    """Simple parser to find import specifiers in TypeScript code"""
    # This is a simplified version that finds common import patterns
    import_patterns = [
        r'import\s+(?:.*?from\s+)?["\']([^"\']+)["\']',
        r'from\s+["\']([^"\']+)["\']',
        r'import\(["\']([^"\']+)["\']\)',
    ]
    
    for pattern in import_patterns:
        for match in re.finditer(pattern, source_file_text):
            start_pos = match.start(1)
            specifier = match.group(1)
            callback(specifier, start_pos)

def collect_type_script_files_from_roots(scan_roots: List[str]) -> List[str]:
    """Collect all TypeScript files from given roots"""
    files = []
    for root in scan_roots:
        for file_path in Path(root).rglob("*.[jt]s"):
            files.append(str(file_path))
    return files

def resolve_source_roots(repo_root: str, paths: List[str]) -> List[str]:
    """Resolve source roots relative to repo root"""
    return [os.path.join(repo_root, path) for path in paths]

def diff_inventory_entries(expected: List[Dict], actual: List[Dict], compare_func) -> Dict[str, List]:
    """Diff two inventory lists"""
    expected_set = {json.dumps(item, sort_keys=True) for item in expected}
    actual_set = {json.dumps(item, sort_keys=True) for item in actual}
    
    added = [item for item in actual if json.dumps(item, sort_keys=True) not in expected_set]
    removed = [item for item in expected if json.dumps(item, sort_keys=True) not in actual_set]
    
    return {"added": sorted(added, key=lambda x: compare_func(x)), 
            "removed": sorted(removed, key=lambda x: compare_func(x))}

def run_baseline_inventory_check(argv: List[str], 
                                 collect_actual_func,
                                 read_expected_func,
                                 diff_inventory_func,
                                 format_inventory_human_func,
                                 format_entry_func) -> int:
    """Run the baseline inventory check"""
    update_baseline = "--update-baseline" in argv
    
    try:
        actual = asyncio.run(collect_actual_func())
        expected = asyncio.run(read_expected_func())
        
        diff = diff_inventory_func(expected, actual)
        
        if not diff["added"] and not diff["removed"]:
            print("No changes detected.")
            return 0
            
        if update_baseline:
            baseline_path = os.path.join(
                os.path.dirname(os.path.dirname(__file__)),
                "test",
                "fixtures",
                "plugin-extension-import-boundary-inventory.json"
            )
            with open(baseline_path, 'w', encoding='utf-8') as f:
                json.dump(actual, f, indent=2, ensure_ascii=False)
            print(f"Updated baseline with {len(actual)} entries.")
            return 0
        else:
            output_lines = []
            if diff["added"]:
                output_lines.append("Added violations:")
                for entry in diff["added"]:
                    output_lines.append(f"  {format_entry_func(entry)}")
            if diff["removed"]:
                output_lines.append("Removed violations:")
                for entry in diff["removed"]:
                    output_lines.append(f"  {format_entry_func(entry)}")
            
            print(format_inventory_human_func(actual))
            print("\n".join(output_lines))
            return len(diff["added"]) + len(diff["removed"])
    except Exception as e:
        print(f"Error running check: {e}")
        return 1

# Module-level variables
repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
scan_roots = resolve_source_roots(repo_root, ["src/plugins"])
baseline_path = os.path.join(
    repo_root,
    "test",
    "fixtures",
    "plugin-extension-import-boundary-inventory.json"
)
cached_inventory_promise = None
cached_expected_inventory_promise = None

bundled_web_search_providers = {
    "brave", "firecrawl", "gemini", "grok", "kimi", "perplexity"
}
bundled_web_search_plugin_ids = {
    "brave", "firecrawl", "google", "moonshot", "perplexity", "xai"
}

def compare_entries(left: Dict, right: Dict) -> int:
    """Compare two inventory entries for sorting"""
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
        
    reason_cmp = (left["reason"] > right["reason"]) - (left["reason"] < right["reason"])
    return reason_cmp

def classify_resolved_extension_reason(kind: str, resolved_path: str) -> str:
    """Classify the reason for an extension import"""
    verb = ""
    if kind == "export":
        verb = "re-exports"
    elif kind == "dynamic-import":
        verb = "dynamically imports"
    else:
        verb = "imports"
        
    if re.match(r"^extensions/[^/]+/src/", resolved_path):
        return f"{verb} extension implementation from src/plugins"
    elif re.match(r"^extensions/[^/]+/index\.[^/]+$", resolved_path):
        return f"{verb} extension entrypoint from src/plugins"
    else:
        return f"{verb} extension-owned file from src/plugins"

def push_entry(entries: List[Dict], entry: Dict) -> None:
    """Add an entry to the list"""
    entries.append(entry)

def scan_import_boundary_violations(source_file_text: str, file_path: str) -> List[Dict]:
    """Scan for import boundary violations"""
    entries = []
    relative_file = normalize_repo_path(repo_root, file_path)
    
    def process_specifier(specifier: str, pos: int):
        resolved_path = resolve_repo_specifier(repo_root, specifier, file_path)
        if not resolved_path or not resolved_path.startswith(BUNDLED_PLUGIN_PATH_PREFIX):
            return
            
        push_entry(entries, {
            "file": relative_file,
            "line": to_line(source_file_text, pos),
            "kind": "import",
            "specifier": specifier,
            "resolvedPath": resolved_path,
            "reason": classify_resolved_extension_reason("import", resolved_path)
        })
    
    visit_module_specifiers(source_file_text, process_specifier)
    return entries

def scan_web_search_registry_smells(source_file_text: str, file_path: str) -> List[Dict]:
    """Scan for web search registry smells"""
    relative_file = normalize_repo_path(repo_root, file_path)
    if relative_file != "src/plugins/web-search-providers.ts":
        return []
        
    entries = []
    lines = source_file_text.splitlines()
    
    for i, line in enumerate(lines):
        line_number = i + 1
        
        if "web-search-plugin-factory.js" in line:
            push_entry(entries, {
                "file": relative_file,
                "line": line_number,
                "kind": "registry-smell",
                "specifier": "../agents/tools/web-search-plugin-factory.js",
                "resolvedPath": "src/agents/tools/web-search-plugin-factory.js",
                "reason": "imports core-owned web search provider factory into plugin registry"
            })
            
        plugin_match = re.search(r'pluginId:\s*"([^"]+)"', line)
        if plugin_match and plugin_match.group(1) in bundled_web_search_plugin_ids:
            push_entry(entries, {
                "file": relative_file,
                "line": line_number,
                "kind": "registry-smell",
                "specifier": plugin_match.group(1),
                "resolvedPath": relative_file,
                "reason": "hardcodes bundled web search plugin ownership in core registry"
            })
            
        provider_match = re.search(r'id:\s*"(brave|firecrawl|gemini|grok|kimi|perplexity)"', line)
        if provider_match and provider_match.group(1) in bundled_web_search_providers:
            push_entry(entries, {
                "file": relative_file,
                "line": line_number,
                "kind": "registry-smell",
                "specifier": provider_match.group(1),
                "resolvedPath": relative_file,
                "reason": "hardcodes bundled web search provider metadata in core registry"
            })
            
    return entries

def should_skip_file(file_path: str) -> bool:
    """Determine if a file should be skipped"""
    relative_file = normalize_repo_path(repo_root, file_path)
    return (
        relative_file == "src/plugins/bundled-web-search-registry.ts" or
        relative_file.startswith("src/plugins/contracts/") or
        re.match(r"^src/plugins/runtime/runtime-[^/]+-contract\.[cm]?[jt]s$", relative_file) is not None
    )

async def collect_plugin_extension_import_boundary_inventory() -> List[Dict]:
    """Collect the plugin extension import boundary inventory"""
    global cached_inventory_promise
    
    if cached_inventory_promise:
        return await cached_inventory_promise
        
    async def collect_inventory():
        files = [f for f in collect_type_script_files_from_roots(scan_roots) 
                 if not should_skip_file(f)]
        files.sort(key=lambda f: normalize_repo_path(repo_root, f))
        
        entries = []
        for file_path in files:
            try:
                with open(file_path, 'r', encoding='utf-8') as f:
                    source_text = f.read()
                    
                entries.extend(scan_import_boundary_violations(source_text, file_path))
                entries.extend(scan_web_search_registry_smells(source_text, file_path))
            except Exception:
                # Skip files that can't be read/parsed
                pass
                
        entries.sort(key=lambda e: compare_entries(e, {}))
        return entries
        
    cached_inventory_promise = asyncio.create_task(collect_inventory())
    
    try:
        return await cached_inventory_promise
    except Exception as error:
        cached_inventory_promise = None
        raise error

async def read_expected_inventory() -> List[Dict]:
    """Read the expected inventory from the baseline file"""
    global cached_expected_inventory_promise
    
    if cached_expected_inventory_promise:
        return await cached_expected_inventory_promise
        
    try:
        with open(baseline_path, 'r', encoding='utf-8') as f:
            contents = f.read()
        result = json.loads(contents)
        cached_expected_inventory_promise = asyncio.Future()
        cached_expected_inventory_promise.set_result(result)
        return result
    except Exception as error:
        cached_expected_inventory_promise = None
        raise error

def diff_inventory(expected: List[Dict], actual: List[Dict]) -> Dict[str, List]:
    """Diff expected vs actual inventory"""
    return diff_inventory_entries(expected, actual, lambda x: json.dumps(x, sort_keys=True))

def format_inventory_human(inventory: List[Dict]) -> str:
    """Format inventory in human-readable form"""
    if not inventory:
        return ("Rule: src/plugins/** must not import bundled plugin files\n"
                "No plugin import boundary violations found.")
                
    lines = [
        "Rule: src/plugins/** must not import bundled plugin files",
        "Plugin extension import boundary inventory:"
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

def format_entry(entry: Dict) -> str:
    """Format a single entry"""
    return (f"{entry['file']}:{entry['line']} [{entry['kind']}] {entry['reason']} "
            f"({entry['specifier']} -> {entry['resolvedPath']})")

async def run_plugin_extension_import_boundary_check(argv=None, io=None) -> int:
    """Run the plugin extension import boundary check"""
    if argv is None:
        argv = sys.argv[1:]
        
    return await run_baseline_inventory_check(
        argv,
        collect_plugin_extension_import_boundary_inventory,
        read_expected_inventory,
        diff_inventory,
        format_inventory_human,
        format_entry
    )

async def main(argv=None, io=None) -> int:
    """Main function"""
    if argv is None:
        argv = sys.argv[1:]
        
    exit_code = await run_plugin_extension_import_boundary_check(argv, io)
    if not io and exit_code != 0:
        sys.exit(exit_code)
    return exit_code

if __name__ == "__main__":
    asyncio.run(main())
