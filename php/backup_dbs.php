<?php
// abstraction-provenance: {"artifact_sha256": "26ae26fef2ea30826ada6c052182fecac759e8d2fee8ee864a2ca2c630f917e8", "source_sha256": "2650544865ea01173e95c95ab46c2656bb0aba4302c38b2eee3c272f18ba937d", "target_language": "php"}
// backup_dbs.py — portiert nach php
// Quelle: python, OpenClaw@gateway2:tmp/backup_dbs.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
/**
 * Backup docs.db and tree.db with timestamp into /workspace/db/backups
 */
$workspace = getenv('OPENCLAW_WORKSPACE') ?: '/workspace';
$backup_dir = $workspace . '/db/backups';

// Ensure backup_dir exists
if (!is_dir($backup_dir)) {
    mkdir($backup_dir, 0777, true);
}

$timestamp = date('Y-m-d_H-i');
foreach (['docs.db', 'tree.db'] as $db_name) {
    $src = $workspace . '/' . $db_name;
    if (is_file($src)) {
        $dest = $backup_dir . '/' . $timestamp . '_' . $db_name . '.bak';
        if (copy($src, $dest)) {
            echo "Backup created: " . $dest . "\n";
        } else {
            echo "Failed to create backup: " . $dest . "\n";
        }
    } else {
        echo "Source db not found: " . $src . "\n";
    }
}
?>
