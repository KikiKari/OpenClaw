<?php
// abstraction-provenance: {"artifact_sha256": "4c098699a63832db32d97defd695001a7170f2478512f8599717ce177d5e5a87", "source_sha256": "eaf7c1b9d4ce662922c771188667edd2de81df1b7322f1413bed8305d21ccde2", "target_language": "php"}
// cli.js — portiert nach php
// Quelle: javascript, OpenClaw@gateway1:skills/model-usage/cli.js
// auch in: OpenClaw@gateway2:skills/model-usage/cli.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
require_once './index.php';
$skill = new ModelUsageSkill();
$skill->run(array_slice($argv, 1));
?>
