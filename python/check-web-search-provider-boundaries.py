#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "c84a1527e53b7f23157bfcbb622d325be1217fe210de765f936d3c39aa7076a8", "source_sha256": "c47ace2bc6f762788a05d3adebd1d6a0eab97a57ad4d2b2994bb12d1c4c07dd0", "target_language": "python"}
# check-web-search-provider-boundaries.mjs — portiert nach python
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-web-search-provider-boundaries.mjs
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import asyncio
import json
import os
import sys
from pathlib import Path
from typing import List, Dict, Any, Tuple, Set

# Import utility functions (assuming they are available in Python equivalents)
# For this translation, we'll implement the necessary utilities inline

def file_url_to_path(url: str) -> str:
    """Convert file URL to path"""
    if url.startswith('file://'):
        return url[7:]  # Remove 'file://' prefix
    return url

def resolve_path(path_str: str) -> str:
    """Resolve path to absolute path"""
    return os.path.abspath(path_str)

def read_file(filepath: str) -> str:
    """Read file content"""
    with open(filepath, 'r', encoding='utf-8') as f:
        return f.read()

def write_file(filepath: str, content: str) -> None:
    """Write content to file"""
    with open(filepath, 'w', encoding='utf-8') as f:
        f.write(content)

async def collect_source_file_contents(repo_root: str, scan_roots: List[str], 
                                       scan_extensions: Set[str], ignored_dir_names: Set[str]) -> List[Dict]:
    """Collect source file contents"""
    files = []
    
    for scan_root in scan_roots:
        root_path = os.path.join(repo_root, scan_root)
        if not os.path.exists(root_path):
            continue
            
        for dirpath, dirnames, filenames in os.walk(root_path):
            # Filter out ignored directories
            dirnames[:] = [d for d in dirnames if d not in ignored_dir_names]
            
            for filename in filenames:
                _, ext = os.path.splitext(filename)
                if ext in scan_extensions:
                    filepath = os.path.join(dirpath, filename)
                    relative_file = os.path.relpath(filepath, repo_root)
                    
                    try:
                        with open(filepath, 'r', encoding='utf-8') as f:
                            content = f.read()
                        files.append({
                            'relativeFile': relative_file.replace('\\', '/'),
                            'content': content
                        })
                    except Exception:
                        # Skip files that can't be read
                        pass
                        
    return files

def diff_inventory_entries(expected: List[Dict], actual: List[Dict], compare_func) -> Tuple[List[Dict], List[Dict]]:
    """Diff inventory entries"""
    expected_sorted = sorted(expected, key=lambda x: (
        x.get('provider', ''), 
        x.get('file', ''), 
        x.get('line', 0), 
        x.get('reason', '')
    ))
    
    actual_sorted = sorted(actual, key=lambda x: (
        x.get('provider', ''), 
        x.get('file', ''), 
        x.get('line', 0), 
        x.get('reason', '')
    ))
    
    # Find missing entries (in expected but not in actual)
    missing = []
    actual_set = set((entry.get('provider'), entry.get('file'), entry.get('line'), entry.get('reason')) 
                     for entry in actual_sorted)
    
    for entry in expected_sorted:
        key = (entry.get('provider'), entry.get('file'), entry.get('line'), entry.get('reason'))
        if key not in actual_set:
            missing.append(entry)
    
    # Find extra entries (in actual but not in expected)
    extra = []
    expected_set = set((entry.get('provider'), entry.get('file'), entry.get('line'), entry.get('reason')) 
                       for entry in expected_sorted)
    
    for entry in actual_sorted:
        key = (entry.get('provider'), entry.get('file'), entry.get('line'), entry.get('reason'))
        if key not in expected_set:
            extra.append(entry)
            
    return missing, extra

def run_baseline_inventory_check(argv: List[str], io: Any, collect_actual, read_expected, 
                                 diff_inventory, format_inventory_human, format_entry) -> int:
    """Run baseline inventory check"""
    update_baseline = '--update-baseline' in argv
    
    try:
        actual = asyncio.run(collect_actual())
        expected = read_expected()
        
        missing, extra = diff_inventory(expected, actual)
        
        if not missing and not extra:
            if not io:
                print("Web search provider boundary check passed.")
            return 0
        
        output_lines = []
        if missing:
            output_lines.append("Missing web search provider boundary entries:")
            for entry in missing:
                output_lines.append(f"  - {format_entry(entry)}")
                
        if extra:
            output_lines.append("Extra web search provider boundary entries:")
            for entry in extra:
                output_lines.append(f"  - {format_entry(entry)}")
                
        if io:
            io.write('\n'.join(output_lines) + '\n')
        else:
            print('\n'.join(output_lines))
            
        if update_baseline:
            baseline_path = os.path.join(os.path.dirname(__file__), "..", "test", "fixtures", 
                                        "web-search-provider-boundary-inventory.json")
            with open(baseline_path, 'w', encoding='utf-8') as f:
                json.dump(actual, f, indent=2, ensure_ascii=False)
            if not io:
                print("Baseline updated.")
            return 0
            
        return 1
        
    except Exception as e:
        if io:
            io.write(f"Error running web search provider boundary check: {e}\n")
        else:
            print(f"Error running web search provider boundary check: {e}")
        return 1

repo_root = resolve_path(os.path.join(os.path.dirname(__file__), ".."))
baseline_path = os.path.join(repo_root, "test", "fixtures", "web-search-provider-boundary-inventory.json")

scan_roots = ["src"]
scan_extensions = {".ts", ".js", ".mjs", ".cjs"}
ignored_dir_names = {".artifacts", ".git", ".turbo", "build", "coverage", "dist", "extensions", "node_modules"}

bundled_provider_plugin_to_search_provider = {
    "brave": "brave",
    "firecrawl": "firecrawl",
    "google": "gemini",
    "moonshot": "kimi",
    "perplexity": "perplexity",
    "xai": "grok",
}

provider_ids = {"brave", "firecrawl", "gemini", "grok", "kimi", "perplexity", "shared"}

allowed_generic_files = {
    "src/agents/tools/web-search.ts",
    "src/commands/onboard-search.ts",
    "src/plugins/bundled-web-search-registry.ts",
    "src/secrets/runtime-web-tools.ts",
    "src/web-search/runtime.ts",
}

ignored_files = {
    "src/config/config.web-search-provider.test.ts",
    "src/plugins/contracts/loader.contract.test.ts",
    "src/plugins/contracts/registry.contract.test.ts",
    "src/plugins/web-search-providers.test.ts",
    "src/secrets/runtime-web-tools.test.ts",
}

web_search_provider_inventory_promise = None

def compare_inventory_entries(left: Dict, right: Dict) -> int:
    """Compare inventory entries for sorting"""
    provider_cmp = (left.get('provider', '') > right.get('provider', '')) - (left.get('provider', '') < right.get('provider', ''))
    if provider_cmp != 0:
        return provider_cmp
        
    file_cmp = (left.get('file', '') > right.get('file', '')) - (left.get('file', '') < right.get('file', ''))
    if file_cmp != 0:
        return file_cmp
        
    line_cmp = left.get('line', 0) - right.get('line', 0)
    if line_cmp != 0:
        return line_cmp
        
    return (left.get('reason', '') > right.get('reason', '')) - (left.get('reason', '') < right.get('reason', ''))

def push_entry(inventory: List[Dict], entry: Dict) -> None:
    """Add entry to inventory with validation"""
    if entry.get('provider') not in provider_ids:
        raise ValueError(f"Unknown provider id in boundary inventory: {entry.get('provider')}")
    inventory.append(entry)

def scan_web_search_provider_registry(lines: List[str], relative_file: str, inventory: List[Dict]) -> None:
    """Scan web search provider registry"""
    for index, line in enumerate(lines):
        line_number = index + 1
        
        if "firecrawl-search-provider.js" in line:
            push_entry(inventory, {
                "provider": "shared",
                "file": relative_file,
                "line": line_number,
                "reason": "imports extension web search provider implementation into core registry",
            })
            
        if "web-search-plugin-factory.js" in line:
            push_entry(inventory, {
                "provider": "shared",
                "file": relative_file,
                "line": line_number,
                "reason": "imports shared web search provider registration helper into core registry",
            })
            
        plugin_match = None
        if 'pluginId:' in line:
            # Simple regex-like matching
            start = line.find('pluginId:')
            if start != -1:
                quote_start = line.find('"', start)
                if quote_start != -1:
                    quote_end = line.find('"', quote_start + 1)
                    if quote_end != -1:
                        plugin_match = [None, line[quote_start+1:quote_end]]
                        
        provider_from_plugin = None
        if plugin_match:
            provider_from_plugin = bundled_provider_plugin_to_search_provider.get(plugin_match[1])
            
        if provider_from_plugin:
            push_entry(inventory, {
                "provider": provider_from_plugin,
                "file": relative_file,
                "line": line_number,
                "reason": "hardcodes bundled web search plugin ownership in core registry",
            })
            
        provider_match = None
        if 'id:' in line:
            # Simple regex-like matching for provider ID
            start = line.find('id:')
            if start != -1:
                quote_start = line.find('"', start)
                if quote_start != -1:
                    quote_end = line.find('"', quote_start + 1)
                    if quote_end != -1:
                        provider_id = line[quote_start+1:quote_end]
                        if provider_id in {"brave", "firecrawl", "gemini", "grok", "kimi", "perplexity"}:
                            provider_match = [None, provider_id]
                            
        if provider_match:
            push_entry(inventory, {
                "provider": provider_match[1],
                "file": relative_file,
                "line": line_number,
                "reason": "hardcodes bundled web search provider id in core registry",
            })

def scan_generic_core_imports(lines: List[str], relative_file: str, inventory: List[Dict]) -> None:
    """Scan generic core imports"""
    if relative_file in allowed_generic_files:
        return
        
    for index, line in enumerate(lines):
        line_number = index + 1
        
        if "web-search-providers.js" in line:
            push_entry(inventory, {
                "provider": "shared",
                "file": relative_file,
                "line": line_number,
                "reason": "imports bundled web search registry outside allowed generic plumbing",
            })
            
        if "web-search-plugin-factory.js" in line:
            push_entry(inventory, {
                "provider": "shared",
                "file": relative_file,
                "line": line_number,
                "reason": "imports web search provider registration helper outside extensions",
            })

async def collect_web_search_provider_boundary_inventory() -> List[Dict]:
    """Collect web search provider boundary inventory"""
    global web_search_provider_inventory_promise
    
    if web_search_provider_inventory_promise is None:
        async def _collect():
            inventory = []
            files = await collect_source_file_contents(
                repo_root,
                scan_roots,
                scan_extensions,
                ignored_dir_names
            )
            
            for file_data in files:
                relative_file = file_data['relativeFile']
                content = file_data['content']
                
                if relative_file in ignored_files or ".test." in relative_file:
                    continue
                    
                lines = content.splitlines()
                
                if relative_file == "src/plugins/web-search-providers.ts":
                    scan_web_search_provider_registry(lines, relative_file, inventory)
                    continue
                    
                scan_generic_core_imports(lines, relative_file, inventory)
                
            # Sort inventory using the comparison function
            return sorted(inventory, key=lambda x: (
                x.get('provider', ''), 
                x.get('file', ''), 
                x.get('line', 0), 
                x.get('reason', '')
            ))
            
        web_search_provider_inventory_promise = _collect()
        
    return await web_search_provider_inventory_promise

def read_expected_inventory() -> List[Dict]:
    """Read expected inventory from baseline file"""
    try:
        with open(baseline_path, 'r', encoding='utf-8') as f:
            return json.load(f)
    except FileNotFoundError:
        return []
    except Exception:
        raise

def diff_inventory(expected: List[Dict], actual: List[Dict]) -> Tuple[List[Dict], List[Dict]]:
    """Diff inventory entries"""
    return diff_inventory_entries(expected, actual, compare_inventory_entries)

def format_inventory_human(inventory: List[Dict]) -> str:
    """Format inventory for human readable output"""
    if not inventory:
        return "No web search provider boundary inventory entries found."
        
    lines = ["Web search provider boundary inventory:"]
    active_provider = ""
    
    for entry in inventory:
        provider = entry.get('provider', '')
        if provider != active_provider:
            active_provider = provider
            lines.append(f"{active_provider}:")
        lines.append(f"  - {entry.get('file', '')}:{entry.get('line', '')} {entry.get('reason', '')}")
        
    return "\n".join(lines)

def format_entry(entry: Dict) -> str:
    """Format single entry"""
    return f"{entry.get('provider', '')} {entry.get('file', '')}:{entry.get('line', '')} {entry.get('reason', '')}"

async def run_web_search_provider_boundary_check(argv=None, io=None) -> int:
    """Run web search provider boundary check"""
    if argv is None:
        argv = sys.argv[1:]
        
    return await run_baseline_inventory_check(
        argv,
        io,
        collect_web_search_provider_boundary_inventory,
        read_expected_inventory,
        diff_inventory,
        format_inventory_human,
        format_entry
    )

async def main(argv=None, io=None) -> int:
    """Main function"""
    if argv is None:
        argv = sys.argv[1:]
        
    exit_code = await run_web_search_provider_boundary_check(argv, io)
    
    if not io and exit_code != 0:
        sys.exit(exit_code)
        
    return exit_code

if __name__ == "__main__":
    # Check if this script is being run directly
    if len(sys.argv) > 0 and sys.argv[0] == __file__:
        asyncio.run(main())
