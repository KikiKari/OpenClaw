#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "123dc76857d07f0ac03bfe413e5aea3d1a21a4b95ba73f47e8093d703a0b0ea8", "source_sha256": "36769f4d9068a7dcc3e9eadc13797e636b9ff8e95177f59ed474f4c15952f4db", "target_language": "python"}
# check-sdk-package-extension-import-boundary.mjs — portiert nach python
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-sdk-package-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

import json
import os
import sys
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple
import subprocess

# Import TypeScript parser if available, otherwise use a basic approach
try:
    import tslint  # This is a placeholder; actual TypeScript parsing would require a different approach
    TYPESCRIPT_AVAILABLE = True
except ImportError:
    TYPESCRIPT_AVAILABLE = False

# Constants
BUNDLED_PLUGIN_PATH_PREFIX = "@bundled-plugins/"  # Adjust this as needed


def get_script_dir() -> Path:
    """Get the directory containing this script."""
    return Path(__file__).parent.resolve()


def normalize_repo_path(repo_root: Path, file_path: str) -> str:
    """Normalize a file path relative to the repository root."""
    try:
        return str(Path(file_path).relative_to(repo_root))
    except ValueError:
        return file_path


def resolve_repo_specifier(repo_root: Path, specifier: str, file_path: str) -> Optional[str]:
    """Resolve a module specifier to a path within the repository."""
    if specifier.startswith(BUNDLED_PLUGIN_PATH_PREFIX):
        return specifier
    return None


def to_line(source_file_content: str, node_line: int) -> int:
    """Convert AST node position to line number."""
    return node_line


def write_line(stream, text: str) -> None:
    """Write a line to the given stream."""
    stream.write(text + "\n")


def resolve_source_roots(repo_root: Path, roots: List[str]) -> List[Path]:
    """Resolve source roots to absolute paths."""
    result = []
    for root in roots:
        full_path = repo_root / root
        if full_path.exists():
            result.append(full_path)
    return result


def collect_typescript_files_from_roots(scan_roots: List[Path]) -> List[str]:
    """Collect all TypeScript files from the given roots."""
    files = []
    for root in scan_roots:
        for ext in [".ts", ".tsx"]:
            files.extend([str(f) for f in root.rglob(f"*{ext}")])
    return files


def compare_entries(left: Dict[str, Any], right: Dict[str, Any]) -> int:
    """Compare two inventory entries for sorting."""
    comparisons = [
        (left["file"], right["file"]),
        (left["line"] - right["line"], 0),
        (left["kind"], right["kind"]),
        (left["specifier"], right["specifier"]),
        (left["reason"], right["reason"])
    ]
    
    for l_val, r_val in comparisons[:-1]:
        if isinstance(l_val, str):
            cmp_result = (l_val > r_val) - (l_val < r_val)
            if cmp_result != 0:
                return cmp_result
        elif isinstance(l_val, int) and l_val != 0:
            return 1 if l_val > 0 else -1
    
    # Last comparison
    l_val, r_val = comparisons[-1]
    return (l_val > r_val) - (l_val < r_val)


def classify_resolved_extension_reason(kind: str) -> str:
    """Classify the reason for importing bundled plugin files."""
    verbs = {
        "export": "re-exports",
        "dynamic-import": "dynamically imports",
        "import": "imports"
    }
    verb = verbs.get(kind, "imports")
    return f"{verb} bundled plugin file from sdk/package boundary"


def should_skip_file(file_path: str, repo_root: Path) -> bool:
    """Determine if a file should be skipped during scanning."""
    relative_file = normalize_repo_path(repo_root, file_path)
    return relative_file.startswith("packages/plugin-sdk/dist/")


def should_parse_source(source: str) -> bool:
    """Check if source contains references to bundled plugins."""
    return BUNDLED_PLUGIN_PATH_PREFIX in source


def find_imports_in_file(file_path: str) -> List[Dict[str, Any]]:
    """Find all imports in a TypeScript file."""
    imports = []
    
    try:
        with open(file_path, 'r', encoding='utf-8') as f:
            content = f.read()
            
        # Simple regex-based detection of imports (this is simplified)
        import_lines = []
        for i, line in enumerate(content.split('\n'), 1):
            stripped = line.strip()
            if any(stripped.startswith(prefix) for prefix in ['import ', 'export ', 'require(']):
                import_lines.append((i, stripped))
        
        for line_num, line in import_lines:
            # Very basic parsing - in reality you'd want proper AST parsing
            if BUNDLED_PLUGIN_PATH_PREFIX in line:
                imports.append({
                    "line": line_num,
                    "specifier": line,  # Simplified
                    "kind": "import" if "import " in line else "export"
                })
                
    except Exception as e:
        print(f"Error reading {file_path}: {e}", file=sys.stderr)
        
    return imports


def scan_import_boundary_violations(file_path: str, repo_root: Path) -> List[Dict[str, Any]]:
    """Scan a file for import boundary violations."""
    entries = []
    relative_file = normalize_repo_path(repo_root, file_path)
    
    try:
        with open(file_path, 'r', encoding='utf-8') as f:
            content = f.read()
            
        if not should_parse_source(content):
            return entries
            
        imports = find_imports_in_file(file_path)
        
        for imp in imports:
            specifier = imp["specifier"]
            resolved_path = resolve_repo_specifier(repo_root, specifier, file_path)
            
            if resolved_path and resolved_path.startswith(BUNDLED_PLUGIN_PATH_PREFIX):
                entries.append({
                    "file": relative_file,
                    "line": imp["line"],
                    "kind": imp["kind"],
                    "specifier": specifier,
                    "resolvedPath": resolved_path,
                    "reason": classify_resolved_extension_reason(imp["kind"])
                })
                
    except Exception as e:
        print(f"Error processing {file_path}: {e}", file=sys.stderr)
        
    return entries


def collect_sdk_package_extension_import_boundary_inventory(
    repo_root: Path, 
    scan_roots: List[Path]
) -> List[Dict[str, Any]]:
    """Collect SDK package extension import boundary inventory."""
    files = collect_typescript_files_from_roots(scan_roots)
    filtered_files = [f for f in files if not should_skip_file(f, repo_root)]
    sorted_files = sorted(filtered_files, key=lambda x: normalize_repo_path(repo_root, x))
    
    all_entries = []
    for file_path in sorted_files:
        entries = scan_import_boundary_violations(file_path, repo_root)
        all_entries.extend(entries)
    
    # Sort entries
    all_entries.sort(key=lambda x: (
        x["file"], 
        x["line"], 
        x["kind"], 
        x["specifier"], 
        x["reason"]
    ))
    
    return all_entries


def format_inventory_human(inventory: List[Dict[str, Any]]) -> str:
    """Format inventory in human-readable form."""
    if len(inventory) == 0:
        return ("Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files\n"
                "No sdk/package import boundary violations found.")
    
    lines = [
        "Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files",
        "SDK/package extension import boundary inventory:"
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


def main(argv=None, io=None) -> int:
    """Main function."""
    if argv is None:
        argv = sys.argv[1:]
    
    if io is None:
        io = {"stdout": sys.stdout, "stderr": sys.stderr}
    
    json_output = "--json" in argv
    repo_root = get_script_dir().parent
    scan_roots = resolve_source_roots(repo_root, [Path("src/plugin-sdk"), Path("packages")])
    
    try:
        inventory = collect_sdk_package_extension_import_boundary_inventory(repo_root, scan_roots)
        
        if json_output:
            write_line(io["stdout"], json.dumps(inventory, indent=2))
        else:
            write_line(io["stdout"], format_inventory_human(inventory))
            status = "Boundary is clean." if len(inventory) == 0 else "Boundary has violations."
            write_line(io["stdout"], status)
            
        return 0 if len(inventory) == 0 else 1
        
    except Exception as e:
        write_line(io["stderr"], f"Error: {e}")
        return 1


if __name__ == "__main__":
    exit_code = main()
    sys.exit(exit_code)
