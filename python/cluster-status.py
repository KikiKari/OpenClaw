#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "a997d5aba991d687eb66cf17c6d2785ba9c9843673cbed017a2ea832d21455dd", "source_sha256": "4014e0481a6bcdf0b187f24f14803d9cc8965cd80dd501cbf5b9be069c10712a", "target_language": "python"}
# cluster-status.rb — portiert nach python
# Quelle: ruby, OpenClaw@main:examples/cluster-status.rb
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import os
import sys
import json
from urllib.request import urlopen
from urllib.error import URLError
from concurrent.futures import ThreadPoolExecutor, as_completed

NODES = os.environ.get('OPENCLAW_NODES', 'localhost:8080,localhost:8081').split(',')

def check_node(host, port):
    try:
        url = f'http://{host}:{port}/health'
        response = urlopen(url, timeout=3)
        return {
            'node': f'{host}:{port}',
            'status': response.getcode(),
            'ok': response.getcode() == 200
        }
    except URLError as e:
        return {
            'node': f'{host}:{port}',
            'status': 0,
            'ok': False,
            'error': str(e.reason) if hasattr(e, 'reason') else str(e)
        }
    except Exception as e:
        return {
            'node': f'{host}:{port}',
            'status': 0,
            'ok': False,
            'error': str(e)
        }

with ThreadPoolExecutor() as executor:
    futures = []
    for node in NODES:
        parts = node.split(':')
        host = parts[0]
        port = parts[1] if len(parts) > 1 else '8080'
        futures.append(executor.submit(check_node, host, port))
    
    results = [future.result() for future in as_completed(futures)]

for r in results:
    status_symbol = '✓' if r['ok'] else '✗'
    print(f"{status_symbol} {r['node']} — {r['status']}")
