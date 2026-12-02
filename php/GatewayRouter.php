<?php
// abstraction-provenance: {"artifact_sha256": "bbd7653c64ae232bf8dcadbc09c616edad5b95c12593b83af12efd8978802436", "source_sha256": "892119212006951803be1acaf07f1b8a5e812a5dea30f1b780f9d1d935ea8b4f", "target_language": "php"}
// GatewayRouter.fs — portiert nach php
// Quelle: fsharp, OpenClaw@main:examples/GatewayRouter.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
// OpenClaw gateway router — upstream node selection (port of nginx-gateway)
$nodes = array("gateway1.openclaw.internal", "gateway2.openclaw.internal");

function getNode($nodes) {
    return $nodes[array_rand($nodes)];
}

echo "OpenClaw routing to: " . getNode($nodes) . "\n";

?>
