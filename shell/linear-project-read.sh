#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "c113a44494064bf2d06041a36b7c5a25406dd2d39660a59ab4934054bd6c0870", "source_sha256": "c68129cb81421b5e40a7a2af667b4af2f8238b64a02c9336097587d0be4d9bf6", "target_language": "shell"}
# linear-project-read.py — portiert nach shell
# Quelle: python, Manager: linear-project-read.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

key="${LINEAR_API:-}"
if [[ -z "$key" ]]; then
    echo "LINEAR_API is not set in this shell." >&2
    exit 1
fi

query() {
    local document="$1"
    local variables="$2"
    local payload
    payload=$(printf '{"query": "%s", "variables": %s}' "$document" "$variables")
    local response
    response=$(curl -s --max-time 30 \
        -X POST \
        -H "Authorization: $key" \
        -H "Content-Type: application/json" \
        -d "$payload" \
        https://api.linear.app/graphql)
    local result
    result=$(echo "$response" | jq -c '.')
    if echo "$result" | jq -e '.errors' > /dev/null 2>&1; then
        echo "$result" | jq -c '.errors'
        exit 1
    fi
    echo "$result" | jq -c '.data'
}

project_query='query($after: String) { projects(first: 100, after: $after) { nodes { id name slugId url } pageInfo { hasNextPage endCursor } } }'
cursor=""
project_json=""
while true; do
    page=$(query "$project_query" "{\"after\": \"$cursor\"}")
    project=$(echo "$page" | jq -c '.projects.nodes[] | select(.slugId == "d6a29bedb6a1")')
    if [[ -n "$project_json" ]]; then
        break
    fi
    if [[ -z "$project" ]]; then
        cursor=$(echo "$page" | jq -r '.pageInfo.endCursor')
    else
        project_json="$project"
        break
    fi
done

if [[ -z "$project_json" ]]; then
    echo "Project d6a29bedb6a1 not found or inaccessible." >&2
    exit 1
fi

issues_query='query($id: String!, $after: String) { project(id: $id) { issues(first: 100, after: $after) { nodes { identifier title description url state { name type } } pageInfo { hasNextPage endCursor } } } }'
cursor=""
issues_json="[]"
while true; do
    page=$(query "$issues_query" "{\"id\": \"$project_json\", \"after\": \"$cursor\"}")
    issues=$(echo "$page" | jq -c '.project.issues.nodes[]')
    if [[ -n "$issues" ]]; then
        issues_json=$(echo "$issues_json" | jq --argjson item "$issues" '. + [$item]')
    fi
    if echo "$page" | jq -e '.project.issues.pageInfo.hasNextPage' > /dev/null 2>&1; then
        cursor=$(echo "$page" | jq -r '.project.issues.pageInfo.endCursor')
    else
        break
    fi
done

echo "$(echo "{\"project\": $project_json, \"issues\": $issues_json}" | jq -c '.')"
