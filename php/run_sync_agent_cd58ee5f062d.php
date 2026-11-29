<?php
// abstraction-provenance: {"artifact_sha256": "55702e5205565f0ed839e9e184fa6911e4a593fb312293407c0c193161634a80", "source_sha256": "c372bc97113533b0ca2400d318d3cd0e8cd55cea37f0cc563ab714990cc9efb6", "target_language": "php"}
// run_sync_agent.py — portiert nach php
// Quelle: python, OpenClaw@gateway2:scripts/run_sync_agent.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
// Sandbox-Wrapper für sync_agent.php: mappt hartcodierte Host-Pfade auf /workspace.

$workspace = '/workspace';

// Pfade zur Include-Path hinzufügen
set_include_path(get_include_path() . PATH_SEPARATOR . $workspace . '/scripts');
set_include_path(get_include_path() . PATH_SEPARATOR . $workspace . '/skills/clawhub-git-sync-agent/scripts');

// sync_agent einbinden
require_once 'sync_agent.php';

// Globale Variablen im sync_agent anpassen
$clawhub_dir = $workspace . '/skills';
$git_dir = $workspace . '/git/skills';
$state_file = $workspace . '/db/sync_state.json';

// Globale Variablen im sync_agent setzen
$GLOBALS['CLAWHUB_DIR'] = $clawhub_dir;
$GLOBALS['GIT_DIR'] = $git_dir;
$GLOBALS['STATE_FILE'] = $state_file;

// Hauptfunktion ausführen, falls als Skript aufgerufen
if (basename(__FILE__) === basename($_SERVER['SCRIPT_FILENAME'])) {
    main();
}
?>
