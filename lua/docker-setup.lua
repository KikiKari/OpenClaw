#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "9166735efc21961412f696b1cf0feba18b9b47616ef3182b37719a55a369ec87", "source_sha256": "95615daf15acdd0cdb8f7ee4c511a1482058ef3793d285e75dace6c512c7b768", "target_language": "lua"}
-- docker-setup.sh — portiert nach lua
-- Quelle: shell, Manager: docker-setup.sh
-- Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

local ROOT_DIR = os.getenv("ROOT_DIR") or "."
local SCRIPT_PATH = ROOT_DIR .. "/scripts/docker/setup.sh"

if not vim.fs.exists(SCRIPT_PATH) then
  io.stderr:write("Docker setup script not found at " .. SCRIPT_PATH .. "\n")
  os.exit(1)
end

vim.system.execute({ SCRIPT_PATH, ... })
