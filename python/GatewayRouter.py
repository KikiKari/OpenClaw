#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "bb7e7c8bcaabe788c4bff94015e6e07b6f2062b4792d1054ab5cbff77978f9b8", "source_sha256": "892119212006951803be1acaf07f1b8a5e812a5dea30f1b780f9d1d935ea8b4f", "target_language": "python"}
# GatewayRouter.fs — portiert nach python
# Quelle: fsharp, OpenClaw@main:examples/GatewayRouter.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import random
import sys

# OpenClaw gateway router — upstream node selection (port of nginx-gateway)
nodes = ["gateway1.openclaw.internal", "gateway2.openclaw.internal"]

def get_node():
    return random.choice(nodes)

if __name__ == "__main__":
    print(f"OpenClaw routing to: {get_node()}")
    sys.exit(0)
