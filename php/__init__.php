<?php
// abstraction-provenance: {"artifact_sha256": "e8427b89b07b8a70465184f58fbe819bb4146726de8d1a0ad39f9b378a035680", "source_sha256": "88fbcda88e25b0a38b674d52fb246c3b91c66a08da5e4322085901c6ac8c9a99", "target_language": "php"}
// __init__.py — portiert nach php
// Quelle: python, OpenClaw@main:openclaw/__init__.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
// This file is part of the gateway package
// Version: 0.1.0a1

// In PHP, we don't have the same module system as Python
// So we'll need to include the necessary files directly
require_once __DIR__ . '/client.php';
require_once __DIR__ . '/cluster.php';

// Define version constant for the package
define('GATEWAY_VERSION', '0.1.0a1');

// In PHP, we typically don't need __all__ equivalent since 
// classes are automatically available when files are included
?>
