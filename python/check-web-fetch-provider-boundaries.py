#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "e36b001ba73830220e709b49a62dc358e388edc7f33780650f0111ba6873db37", "source_sha256": "985a6e74b1c93d7da6785e84948f538b4b674666c43573cc204c1a016a1871ba", "target_language": "python"}
# check-web-fetch-provider-boundaries.mjs — portiert nach python
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-web-fetch-provider-boundaries.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

import os
import sys
import json
import re
from pathlib import Path

# Import shared utilities
sys.path.append(str(Path(__file__).parent))
from lib.source_file_scan_cache import collect_source_file_contents
from lib.ts_guard_utils import run_as_script

repo_root = Path(__file__).parent.parent
scan_extensions = {".ts", ".js", ".mjs", ".cjs"}
ignored_dir_names = {".artifacts", ".git", ".turbo", "build", "coverage", "dist", "extensions", "node_modules"}
allowed_files = {
    "src/agents/tools/web-fetch.test-harness.ts",
    "src/config/legacy-web-fetch.ts",
    "src/config/zod-schema.agent-runtime.ts",
    "src/secrets/target-registry-data.ts"
}
suspicious_patterns = [
    re.compile(r"fetchFirecrawlContent"),
    re.compile(r"firecrawl-fetch-provider\.js"),
    re.compile(r"createFirecrawlWebFetchProvider"),
    re.compile(r'providerId:\s*"firecrawl"'),
    re.compile(r'provider:\s*"firecrawl"'),
    re.compile(r'id:\s*"firecrawl"')
]

def collect_web_fetch_provider_boundary_violations():
    violations = []
    files = collect_source_file_contents(
        repo_root=str(repo_root),
        scan_roots=["src"],
        scan_extensions=scan_extensions,
        ignored_dir_names=ignored_dir_names
    )
    
    for file_info in files:
        relative_file = file_info["relative_file"]
        content = file_info["content"]
        
        if relative_file in allowed_files or ".test." in relative_file:
            continue
            
        lines = content.splitlines()
        for index, line in enumerate(lines):
            if "firecrawl" not in line and "Firecrawl" not in line:
                continue
            if not any(pattern.search(line) for pattern in suspicious_patterns):
                continue
                
            violations.append({
                "file": relative_file,
                "line": index + 1,
                "reason": "core web-fetch runtime/tooling contains Firecrawl-specific fetch logic"
            })
            
    # Sort by file name and then by line number
    violations.sort(key=lambda v: (v["file"], v["line"]))
    return violations

def main(argv=None, io=None):
    if argv is None:
        argv = sys.argv[1:]
        
    json_output = "--json" in argv
    violations = collect_web_fetch_provider_boundary_violations()
    
    def write_stdout(chunk):
        if io and hasattr(io.stdout, 'write'):
            io.stdout.write(chunk)
        else:
            sys.stdout.write(chunk)
            
    def write_stderr(chunk):
        if io and hasattr(io.stderr, 'write'):
            io.stderr.write(chunk)
        else:
            sys.stderr.write(chunk)
            
    if json_output:
        write_stdout(json.dumps(violations, indent=2) + "\n")
    elif violations:
        for violation in violations:
            write_stderr(f"{violation['file']}:{violation['line']} {violation['reason']}\n")
            
    return 0 if len(violations) == 0 else 1

if __name__ == "__main__":
    exit_code = run_as_script(__file__, lambda argv, io: main(argv, io))
    if exit_code != 0:
        sys.exit(exit_code)
