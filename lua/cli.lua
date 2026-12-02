#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "5563cd93f4761104c31f8637a12abd579d5fb4f38ab0e239ab6ff5d07132717e", "source_sha256": "eaf7c1b9d4ce662922c771188667edd2de81df1b7322f1413bed8305d21ccde2", "target_language": "lua"}
-- cli.js — portiert nach lua
-- Quelle: javascript, OpenClaw@gateway1:skills/model-usage/cli.js
-- auch in: OpenClaw@gateway2:skills/model-usage/cli.js
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

local ModelUsageSkill = require('./index.lua')
local skill = ModelUsageSkill.new()
skill:run(arg)
