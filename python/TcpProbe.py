#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "cb15d0ab055ddb4607408e8ecab8081acab021068c03a6674ea75311834a3186", "source_sha256": "c2b5c6193e772e1d85d1d38851933adae8efc85d22a8077ad5708434a5d6ad51", "target_language": "python"}
# TcpProbe.fs — portiert nach python
# Quelle: fsharp, OpenClaw@main:examples/TcpProbe.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import socket
import sys
from concurrent.futures import ThreadPoolExecutor, as_completed

def probe(host: str, port: int, timeout_ms: int) -> bool:
    """OpenClaw TCP port probe (Python) — checks gateway nodes"""
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
            sock.settimeout(timeout_ms / 1000.0)
            result = sock.connect_ex((host, port))
            return result == 0
    except Exception:
        return False

def main():
    nodes = [("localhost", 8080), ("localhost", 8081)]
    
    for host, port in nodes:
        status = "OK  " if probe(host, port, 3000) else "FAIL"
        print(f"{status} {host}:{port}")
    
    return 0

if __name__ == "__main__":
    sys.exit(main())
