#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "82a969060e669e935c6ad346b607ceef2f6f5fd6923a552cd48db9d00cf40cf5", "source_sha256": "ec25e54f5742292c5e08814a4c0a4fcad165fd0f2eee4607e9d5fe063f54f92f", "target_language": "python"}
# LogAnalyzer.fs — portiert nach python
# Quelle: fsharp, OpenClaw@main:examples/LogAnalyzer.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import sys
import re
from collections import defaultdict

# OpenClaw log analyzer (Python) — parses gateway access logs from stdin
pattern = re.compile(r'^(\S+)\s+(INFO|WARN|ERROR)\s+(\S+)\s+(.+)$')

def main():
    counts = defaultdict(int)
    for level in ["INFO", "WARN", "ERROR"]:
        counts[level] = 0

    try:
        for line in sys.stdin:
            line = line.rstrip('\n')
            m = pattern.match(line)
            if m:
                level = m.group(2)
                counts[level] += 1
                if level == "ERROR":
                    print(f"⚠ {m.group(1)} [{m.group(3)}] {m.group(4)}")
    except KeyboardInterrupt:
        pass

    print("\n--- Summary ---")
    for level in ["ERROR", "INFO", "WARN"]:
        print(f"{level}: {counts[level]}")

if __name__ == "__main__":
    main()
