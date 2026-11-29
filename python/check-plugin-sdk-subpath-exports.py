#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "e0ca7c53e0a9feeeed049e8d103a65111c66c734c3cb4e91dd113212a2d5ec34", "source_sha256": "85597ef1ef098f52d77d29971a1d5a46413acf4626a4082cb0d9737d56a44733", "target_language": "python"}
# check-plugin-sdk-subpath-exports.mjs — portiert nach python
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-subpath-exports.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

import json
import os
import sys
from pathlib import Path
from typing import List, Set, Dict, Any
import re

# TypeScript AST simulation using regex parsing
# In a real implementation, you would use a proper TypeScript parser like pyright or tree-sitter

def normalize_repo_path(repo_root: str, file_path: str) -> str:
    """Normalize file path relative to repo root"""
    return os.path.relpath(file_path, repo_root)

def to_line(content: str, pos: int) -> int:
    """Convert character position to line number"""
    return content[:pos].count('\n') + 1

def visit_module_specifiers(content: str, callback):
    """Visit module specifiers in TypeScript code using regex"""
    # This is a simplified approach - in practice you'd want a proper parser
    import_pattern = r'(?:import\s+(?:.*?from\s+)?["\'])(openclaw/plugin-sdk/[^"\']*)["\']'
    require_pattern = r'require\s*\(\s*["\'](openclaw/plugin-sdk/[^"\']*)["\']\s*\)'
    
    for pattern in [import_pattern, require_pattern]:
        for match in re.finditer(pattern, content, re.MULTILINE):
            specifier = match.group(1)
            callback({
                'kind': 'import' if 'import' in pattern else 'require',
                'specifier': specifier,
                'specifier_node': match.start()
            })

def collect_typescript_files_from_roots(scan_roots: List[str], include_tests: bool = False) -> List[str]:
    """Collect all TypeScript files from given roots"""
    files = []
    for root in scan_roots:
        root_path = Path(root)
        if root_path.exists():
            for file_path in root_path.rglob('*'):
                if file_path.suffix in ['.ts', '.tsx'] and (include_tests or 'test' not in str(file_path)):
                    files.append(str(file_path))
    return sorted(files)

def resolve_source_roots(repo_root: str, subdirs: List[str]) -> List[str]:
    """Resolve source roots"""
    return [os.path.join(repo_root, subdir) for subdir in subdirs if os.path.exists(os.path.join(repo_root, subdir))]

def read_package_exports(repo_root: str) -> Set[str]:
    """Read package exports from package.json"""
    package_json_path = os.path.join(repo_root, "package.json")
    with open(package_json_path, 'r', encoding='utf-8') as f:
        package_json = json.load(f)
    
    exports = set()
    for key in package_json.get('exports', {}).keys():
        if key.startswith('./plugin-sdk/'):
            exports.add(key[len('./plugin-sdk/'):])
    return exports

def read_entrypoints(repo_root: str) -> Set[str]:
    """Read entrypoints from plugin-sdk-entrypoints.json"""
    entrypoints_path = os.path.join(repo_root, "scripts/lib/plugin-sdk-entrypoints.json")
    with open(entrypoints_path, 'r', encoding='utf-8') as f:
        entrypoints = json.load(f)
    return set(entrypoint for entrypoint in entrypoints if entrypoint != "index")

def parse_plugin_sdk_subpath(specifier: str) -> str | None:
    """Parse plugin SDK subpath from specifier"""
    if not specifier.startswith("openclaw/plugin-sdk/"):
        return None
    subpath = specifier[len("openclaw/plugin-sdk/"):]
    return subpath if subpath else None

def compare_entries(left: Dict[str, Any], right: Dict[str, Any]) -> int:
    """Compare violation entries for sorting"""
    comparisons = [
        (left['file'], right['file']),
        (left['line'] - right['line']),
        (left['kind'], right['kind']),
        (left['specifier'], right['specifier']),
        (left['subpath'], right['subpath'])
    ]
    
    for comp in comparisons:
        if isinstance(comp, tuple):
            result = (comp[0] > comp[1]) - (comp[0] < comp[1])
            if result != 0:
                return result
        elif comp != 0:
            return comp
    return 0

def collect_violations(repo_root: str, scan_roots: List[str]) -> List[Dict[str, Any]]:
    """Collect violations in imports"""
    entrypoints = read_entrypoints(repo_root)
    exports = read_package_exports(repo_root)
    files = collect_typescript_files_from_roots(scan_roots, include_tests=True)
    files.sort(key=lambda f: normalize_repo_path(repo_root, f))
    violations = []

    for file_path in files:
        with open(file_path, 'r', encoding='utf-8') as f:
            source_text = f.read()

        def push(kind: str, specifier_node: int, specifier: str):
            subpath = parse_plugin_sdk_subpath(specifier)
            if not subpath:
                return

            missing_from = []
            if subpath not in entrypoints:
                missing_from.append("scripts/lib/plugin-sdk-entrypoints.json")
            if subpath not in exports:
                missing_from.append("package.json exports")
            if not missing_from:
                return

            violations.append({
                'file': normalize_repo_path(repo_root, file_path),
                'line': to_line(source_text, specifier_node),
                'kind': kind,
                'specifier': specifier,
                'subpath': subpath,
                'missingFrom': missing_from,
            })

        def callback(match_data):
            push(match_data['kind'], match_data['specifier_node'], match_data['specifier'])

        visit_module_specifiers(source_text, callback)

    # Sort violations
    return sorted(violations, key=lambda v: (
        v['file'],
        v['line'],
        v['kind'],
        v['specifier'],
        v['subpath']
    ))

def main():
    """Main function"""
    script_dir = os.path.dirname(os.path.abspath(__file__))
    repo_root = os.path.normpath(os.path.join(script_dir, ".."))
    scan_roots = resolve_source_roots(repo_root, ["src", "extensions", "scripts", "test"])

    try:
        violations = collect_violations(repo_root, scan_roots)
        if not violations:
            print("OK: all referenced openclaw/plugin-sdk/<subpath> imports are exported.")
            return

        print("Rule: every referenced openclaw/plugin-sdk/<subpath> must exist in the public package exports.")
        for violation in violations:
            print(f"- {violation['file']}:{violation['line']} [{violation['kind']}] {violation['specifier']} missing from {' and '.join(violation['missingFrom'])}")
        sys.exit(1)
        
    except Exception as error:
        print(f"Error: {error}", file=sys.stderr)
        sys.exit(1)

if __name__ == "__main__":
    main()
