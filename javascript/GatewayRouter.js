#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "8f90c6436c4ac965ed83377840be50ea31ef66f210d8b06194890c8f0cd8acef", "source_sha256": "892119212006951803be1acaf07f1b8a5e812a5dea30f1b780f9d1d935ea8b4f", "target_language": "javascript"}
// GatewayRouter.fs — portiert nach javascript
// Quelle: fsharp, OpenClaw@main:examples/GatewayRouter.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// OpenClaw gateway router — upstream node selection (port of nginx-gateway)
const nodes = ["gateway1.openclaw.internal", "gateway2.openclaw.internal"];

function getNode() {
    return nodes[Math.floor(Math.random() * nodes.length)];
}

console.log("OpenClaw routing to: %s", getNode());
