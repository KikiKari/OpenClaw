#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "145b5ff7c95769ea2dac2990a3ae36f2407c35327a2c3c7056a62c32f9697fae", "source_sha256": "114fbf96a97520dcaaa500856f24e0a322ef5d74f968eb5c209a1df6a3b39a06", "target_language": "shell"}
# cluster-manage.ps1 — portiert nach shell
# Quelle: powershell, OpenClaw@main:examples/cluster-manage.ps1
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# OpenClaw cluster management — Bash

ACTION="${1:-Health}"
NODES=("http://localhost:8080" "http://localhost:8081")
TIMEOUT_SEC=5

# Wenn weitere Argumente übergeben werden, überschreiben sie die Standard-Nodes
if [[ $# -gt 1 ]]; then
    NODES=("${@:2}")
fi

invoke_node_request() {
    local uri="$1"
    local method="${2:-GET}"
    local response
    local status_code=0
    local body=""
    local error=""

    if [[ "$method" == "POST" ]]; then
        response=$(curl -s -w "%{http_code}" --max-time "$TIMEOUT_SEC" -X POST "$uri" 2>/dev/null) || {
            error="Connection failed"
            echo "{\"Success\":false,\"StatusCode\":0,\"Error\":\"$error\"}"
            return
        }
    else
        response=$(curl -s -w "%{http_code}" --max-time "$TIMEOUT_SEC" "$uri" 2>/dev/null) || {
            error="Connection failed"
            echo "{\"Success\":false,\"StatusCode\":0,\"Error\":\"$error\"}"
            return
        }
    fi

    status_code="${response: -3}"
    body="${response%???}"

    if [[ "$status_code" =~ ^[2-5][0-9][0-9]$ ]] && [[ "$status_code" -ge 200 ]] && [[ "$status_code" -lt 400 ]]; then
        echo "{\"Success\":true,\"StatusCode\":$status_code,\"Body\":\"$(echo "$body" | sed 's/"/\\"/g')\"}"
    else
        echo "{\"Success\":false,\"StatusCode\":$status_code,\"Error\":\"HTTP $status_code\"}"
    fi
}

case "$ACTION" in
    Health)
        results=()
        for node in "${NODES[@]}"; do
            result=$(invoke_node_request "$node/health")
            success=$(echo "$result" | jq -r '.Success')
            code=$(echo "$result" | jq -r '.StatusCode')
            status="OK"
            if [[ "$success" != "true" ]]; then
                status="FAIL"
            fi
            results+=("$node|$status|$code")
        done

        # Tabellarische Ausgabe
        printf "%-25s %-10s %s\n" "Node" "Status" "Code"
        printf "%-25s %-10s %s\n" "----" "------" "----"
        for entry in "${results[@]}"; do
            IFS='|' read -r node status code <<< "$entry"
            printf "%-25s %-10s %s\n" "$node" "$status" "$code"
        done

        failed_count=0
        for entry in "${results[@]}"; do
            IFS='|' read -r _ status _ <<< "$entry"
            if [[ "$status" == "FAIL" ]]; then
                ((failed_count++))
            fi
        done

        if [[ $failed_count -gt 0 ]]; then
            echo "WARNING: $failed_count node(s) unreachable" >&2
            exit 1
        fi
        ;;
    Restart)
        for node in "${NODES[@]}"; do
            echo "Restarting $node..."
            result=$(invoke_node_request "$node/admin/restart" "POST")
            success=$(echo "$result" | jq -r '.Success')
            error=$(echo "$result" | jq -r '.Error')
            if [[ "$success" == "true" ]]; then
                echo "  OK"
            else
                echo "  WARN: $error"
            fi
        done
        ;;
    Status)
        for node in "${NODES[@]}"; do
            result=$(invoke_node_request "$node/status")
            success=$(echo "$result" | jq -r '.Success')
            body=$(echo "$result" | jq -r '.Body')
            error=$(echo "$result" | jq -r '.Error')
            if [[ "$success" == "true" ]]; then
                echo "$node: $body"
            else
                echo "$node: $error"
            fi
        done
        ;;
    *)
        echo "Invalid action: $ACTION" >&2
        exit 1
        ;;
esac
