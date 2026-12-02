// abstraction-provenance: {"artifact_sha256": "7a700469d6e27834a1198a0e205b0a03a163a39a365f5b75cef845eca75cb505", "source_sha256": "88fbcda88e25b0a38b674d52fb246c3b91c66a08da5e4322085901c6ac8c9a99", "target_language": "fsharp"}
// __init__.py — portiert nach fsharp
// Quelle: python, OpenClaw@main:openclaw/__init__.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

module Gateway

open Client
open Cluster

let __version__ = "0.1.0a1"

// Exported types
type GatewayClient = Client.GatewayClient
type ClusterManager = Cluster.ClusterManager
