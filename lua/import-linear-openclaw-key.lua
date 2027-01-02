#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "68ca96e646d8cff7349fa0ac809f3cecba57cfdf29479c119d25cd08bd183a49", "source_sha256": "a8f632b705e82ee3f3dfc00972780ca43fc083d62c1b5cbe9de55545118c0768", "target_language": "lua"}
-- import-linear-openclaw-key.py — portiert nach lua
-- Quelle: python, Manager: import-linear-openclaw-key.py
-- Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

-- Store the separately supplied OpenClaw Linear key without exposing it.
local os = require "os"
local subprocess = require "subprocess"
local sys = require "sys"

local value = os.getenv("IMPORT_LINEAR_OPENCLAW")
if not value or value:sub(1, 9) ~= "lin_api_" then
    sys.exit("A valid-looking Linear key was not supplied; nothing imported.")
end

local result = subprocess.run({ "openclaw", "secrets", "store", "set", "LINEAR_OPENCLAW_API", "--kind", "secret", "--allow-host", "api.linear.app", "--value-file", "-" },
    { input = value, text = true, capture_output = true })
if result.returncode then
    sys.exit("Import failed; value withheld.")
end
print("Stored LINEAR_OPENCLAW_API with Linear host restriction.")
