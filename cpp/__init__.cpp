// abstraction-provenance: {"artifact_sha256": "df92a2edf2e785be1193ccd6dcdf94b968bbddbabc2014b64a5e9df605f5d156", "source_sha256": "88fbcda88e25b0a38b674d52fb246c3b91c66a08da5e4322085901c6ac8c9a99", "target_language": "cpp"}
// __init__.py — portiert nach cpp
// Quelle: python, OpenClaw@main:openclaw/__init__.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#ifndef GATEWAY_INIT_H
#define GATEWAY_INIT_H

#include <string>
#include <vector>

// Forward declarations for the main classes
class GatewayClient;
class ClusterManager;

// Version information
const std::string __version__ = "0.1.0a1";

// Exported symbols/classes
const std::vector<std::string> __all__ = {"GatewayClient", "ClusterManager"};

#endif // GATEWAY_INIT_H
