#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "f29adbc559eca6b3af7ad56dd8c50fbc2224001f366445c163f38bf1cc96ecb5", "source_sha256": "51f5b34ff6f398ed9eaabc321590a420a098ce02aa3fd8372b46d7bad8523c19", "target_language": "python"}
# check-nodes.ps1 — portiert nach python
# Quelle: powershell, OpenClaw@main:examples/check-nodes.ps1
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import sys
import argparse
import urllib.request
import urllib.error
from urllib.parse import urljoin

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--nodes', nargs='*', default=["http://localhost:8080", "http://localhost:8081"])
    parser.add_argument('--timeout', type=int, default=5)
    args = parser.parse_args()

    for node in args.nodes:
        url = urljoin(node, 'health')
        try:
            req = urllib.request.Request(url)
            with urllib.request.urlopen(req, timeout=args.timeout) as response:
                status_code = response.getcode()
                print(f"OK   {node} -> {status_code}")
        except Exception as e:
            print(f"FAIL {node} -> {str(e)}")

if __name__ == "__main__":
    main()
