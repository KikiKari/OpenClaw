#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "478430a3ffc7d6b9d6f9d16dcb7d85e4fa1f4b41667219c383ba9d550caf8b4e", "source_sha256": "88fbcda88e25b0a38b674d52fb246c3b91c66a08da5e4322085901c6ac8c9a99", "target_language": "lua"}
-- __init__.py — portiert nach lua
-- Quelle: python, OpenClaw@main:openclaw/__init__.py
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

-- Emulation of Python module imports and exports in Lua
local client = require("client")
local cluster = require("cluster")

local M = {}

M.GatewayClient = client.GatewayClient
M.ClusterManager = cluster.ClusterManager

M.__version__ = "0.1.0a1"

-- In Lua, we don't have __all__ equivalent, but we can control what's exported
-- by only putting desired items in the module table M

return M
