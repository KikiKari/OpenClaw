-- abstraction-provenance: {"artifact_sha256": "d5cb762240511b3e5441390848a13e1a395fc4f4bc4f2bdf95858002f56b0bf4", "source_sha256": "1e778e500865ec8868f293682d0359358b7999650097c0c5da223bbfb32103c5", "target_language": "lua"}
-- error-format.mjs — portiert nach lua
-- Quelle: javascript, Manager: error-format.mjs
-- Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

local function formatErrorMessage(error)
  if type(error) == "table" and error.__isError then
    return (error.message or error.name or "Error")
  end
  return tostring(error)
end

return formatErrorMessage
