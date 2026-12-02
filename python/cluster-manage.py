#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "1ede3eb48ebf466849f2aeaebea97adfa39a06c531c0a3d31a9d3cb6fbc183fa", "source_sha256": "114fbf96a97520dcaaa500856f24e0a322ef5d74f968eb5c209a1df6a3b39a06", "target_language": "python"}
# cluster-manage.ps1 — portiert nach python
# Quelle: powershell, OpenClaw@main:examples/cluster-manage.ps1
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw cluster management — Python

import argparse
import json
import sys
import urllib.request
import urllib.error
from typing import List, Dict, Any, Optional
from dataclasses import dataclass

@dataclass
class NodeResponse:
    success: bool
    status_code: int = 0
    body: str = ""
    error: str = ""

def invoke_node_request(uri: str, method: str = "GET", timeout_sec: int = 5) -> NodeResponse:
    """Send HTTP request to node endpoint"""
    try:
        req = urllib.request.Request(uri, method=method)
        with urllib.request.urlopen(req, timeout=timeout_sec) as response:
            return NodeResponse(
                success=True,
                status_code=response.getcode(),
                body=response.read().decode('utf-8')
            )
    except urllib.error.HTTPError as e:
        return NodeResponse(
            success=False,
            status_code=e.code,
            error=str(e)
        )
    except Exception as e:
        return NodeResponse(
            success=False,
            error=str(e)
        )

def health_check(nodes: List[str], timeout_sec: int) -> None:
    """Check health of all nodes"""
    results = []
    for node in nodes:
        r = invoke_node_request(f"{node}/health", timeout_sec=timeout_sec)
        results.append({
            'Node': node,
            'Status': 'OK' if r.success else 'FAIL',
            'Code': r.status_code
        })
    
    # Print table
    print(f"{'Node':<20} {'Status':<10} {'Code':<10}")
    print("-" * 40)
    for result in results:
        print(f"{result['Node']:<20} {result['Status']:<10} {result['Code']:<10}")
    
    failed = sum(1 for r in results if r['Status'] == 'FAIL')
    if failed > 0:
        print(f"\nWARNING: {failed} node(s) unreachable")
        sys.exit(1)

def restart_nodes(nodes: List[str], timeout_sec: int) -> None:
    """Restart all nodes"""
    for node in nodes:
        print(f"Restarting {node}...")
        r = invoke_node_request(f"{node}/admin/restart", method="POST", timeout_sec=timeout_sec)
        if r.success:
            print("  OK")
        else:
            print(f"  WARN: {r.error}")

def status_check(nodes: List[str], timeout_sec: int) -> None:
    """Get status of all nodes"""
    for node in nodes:
        r = invoke_node_request(f"{node}/status", timeout_sec=timeout_sec)
        if r.success:
            print(f"{node}: {r.body}")
        else:
            print(f"{node}: {r.error}")

def main():
    parser = argparse.ArgumentParser(description='OpenClaw cluster management')
    parser.add_argument('--action', choices=['Health', 'Restart', 'Logs', 'Status'], 
                       default='Health', help='Action to perform')
    parser.add_argument('--nodes', nargs='+', 
                       default=['http://localhost:8080', 'http://localhost:8081'],
                       help='List of node URLs')
    parser.add_argument('--timeout', type=int, default=5,
                       help='Request timeout in seconds')
    
    args = parser.parse_args()
    
    if args.action == 'Health':
        health_check(args.nodes, args.timeout)
    elif args.action == 'Restart':
        restart_nodes(args.nodes, args.timeout)
    elif args.action == 'Status':
        status_check(args.nodes, args.timeout)

if __name__ == '__main__':
    main()
