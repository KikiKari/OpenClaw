// abstraction-provenance: {"artifact_sha256": "3a9a4f4807971c5f7611366a59432a9de0d9d41605f5f9ea7e404b2c34ac75e7", "source_sha256": "88fbcda88e25b0a38b674d52fb246c3b91c66a08da5e4322085901c6ac8c9a99", "target_language": "c"}
// __init__.py — portiert nach c
// Quelle: python, OpenClaw@main:openclaw/__init__.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>

// Simulated module imports - in C we'd typically use header files
// #include "client.h"  // would contain GatewayClient definition
// #include "cluster.h" // would contain ClusterManager definition

// Version information
const char* __version__ = "0.1.0a1";

// In C, we don't have a direct equivalent to Python's __all__ list,
// but we can simulate the public API through function declarations
// or a header file that exposes only the intended interface.

// Forward declarations to simulate the public API
// extern void* GatewayClient;    // Placeholder for actual type
// extern void* ClusterManager;   // Placeholder for actual type

// If we were to create a more complete simulation, we might do:
/*
typedef struct {
    void* GatewayClient;
    void* ClusterManager;
} gateway_module_api;

gateway_module_api get_gateway_api() {
    gateway_module_api api = {NULL, NULL};
    return api;
}
*/
