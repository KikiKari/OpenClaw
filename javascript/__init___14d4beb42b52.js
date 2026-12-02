#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "9ff383a309d4ebfed2052be2c0b7154626078283f2e0a73e9f85f93afb879920", "source_sha256": "88fbcda88e25b0a38b674d52fb246c3b91c66a08da5e4322085901c6ac8c9a99", "target_language": "javascript"}
// __init__.py — portiert nach javascript
// Quelle: python, OpenClaw@main:openclaw/__init__.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import { GatewayClient } from './client.js';
import { ClusterManager } from './cluster.js';

const __version__ = "0.1.0a1";
const __all__ = ["GatewayClient", "ClusterManager"];

export { GatewayClient, ClusterManager, __version__, __all__ };
