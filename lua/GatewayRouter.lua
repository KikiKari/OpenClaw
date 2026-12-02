#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "c31c1a6b04ce4d0537f99abe33408d5234b4a42c126143df8b8cdcba15a6ebb2", "source_sha256": "892119212006951803be1acaf07f1b8a5e812a5dea30f1b780f9d1d935ea8b4f", "target_language": "lua"}
-- GatewayRouter.fs — portiert nach lua
-- Quelle: fsharp, OpenClaw@main:examples/GatewayRouter.fs
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

-- OpenClaw gateway router — upstream node selection (port of nginx-gateway)
local nodes = { "gateway1.openclaw.internal", "gateway2.openclaw.internal" }

local function getNode()
    return nodes[math.random(1, #nodes)]
end

-- Main execution
print("OpenClaw routing to: " .. getNode())
return 0
