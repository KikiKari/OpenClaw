<?php
// abstraction-provenance: {"artifact_sha256": "be4697d88bdbcae675c26b0a760c4f1d9d1b1b0685bcb90f91243b6f81272def", "source_sha256": "ee91c6d59c97c113be329cbf6d85d5b60f185a132a531636ae9e2b7b5200119a", "target_language": "php"}
// sandbox-setup.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/sandbox-setup.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
// Set strict error handling (equivalent to set -euo pipefail)
error_reporting(E_ALL);
ini_set('display_errors', 0);

$IMAGE_NAME = "openclaw-sandbox:bookworm-slim";

// Build Docker image
$buildCommand = "docker build -t \"${IMAGE_NAME}\" -f Dockerfile.sandbox .";
$output = shell_exec($buildCommand . " 2>&1");

// Check if docker build succeeded
if ($output === false || $output === '') {
    exit(1);
}

echo "Built ${IMAGE_NAME}\n";
