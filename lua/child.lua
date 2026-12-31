#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "549cc97f08a3f2f544483fb25a359d46e727fbc84277f749606906c08715b60e", "source_sha256": "b8fa852757ea26959778992a4985b2fc0a35da72b550692b444ccd669260f014", "target_language": "lua"}
-- child.js — portiert nach lua
-- Quelle: javascript, Manager: child.js
-- Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

io.write("ready\n")

local keep_alive = nil

local function shutdown()
  if keep_alive then
    os.execute("kill -9 " .. keep_alive)
  end
  os.exit(0)
end

os.set_signal("SIGTERM", shutdown)
os.set_signal("SIGINT", shutdown)
