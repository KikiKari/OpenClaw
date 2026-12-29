<?php
// abstraction-provenance: {"artifact_sha256": "e1f12c91351d7fb8f7c3e3606d453f76e840b3e05a16477ed5977f47b6bc70b9", "source_sha256": "6d4e147e945237ebfaf12074a7a6dc2a6d4af3b7c9b9331248f7400e2a23b4fc", "target_language": "php"}
// sandbox-browser-setup.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/sandbox-browser-setup.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
$imageName = 'openclaw-sandbox-browser:bookworm-slim';

passthru(
    'docker build -t ' . escapeshellarg($imageName) . ' -f ' . escapeshellarg('Dockerfile.sandbox-browser') . ' .',
    $status
);

if ($status !== 0) {
    exit($status);
}

echo "Built {$imageName}\n";
