-- abstraction-provenance: {"artifact_sha256": "abe722ea5506528cc1e14f246807bf5f8aba03f00457e35aae972e3ebad42c49", "source_sha256": "2210ba43f61f1f77e6da672f5512969503e5b29d168141c978d02a2054c544c2", "target_language": "lua"}
-- runtime-postbuild-shared.mjs — portiert nach lua
-- Quelle: javascript, Manager: runtime-postbuild-shared.mjs
-- Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

--- @type string
local fs = require("fs")
local path = require("path")

--- Writes the given contents to the file at [filePath], creating the parent
--- directories as needed. Returns `true` if the file was written (i.e. it did
--- not already exist, or its contents changed), `false` if the contents were
--- identical to what was already stored.
-- @param filePath string
-- @param contents any
-- @return boolean
local function writeTextFileIfChanged(filePath, contents)
  local next = tostring(contents)

  local ok, current = pcall(function()
    return fs.readFileSync(filePath, "utf8")
  end)

  if ok and current == next then
    return false
  end

  fs.mkdirSync(path.dirname(filePath), { recursive = true })
  fs.writeFileSync(filePath, next, "utf8")

  return true
end

--- Removes the file at [filePath] if it exists. Returns `true` on success,
--- `false` if the file could not be removed.
-- @param filePath string
-- @return boolean
local function removeFileIfExists(filePath)
  local ok = pcall(function()
    fs.rmSync(filePath, { force = true })
  end)

  return ok
end

--- Removes the directory at [filePath] (and everything inside it) if it
--- exists. Returns `true` on success, `false` if the directory could not be
--- removed.
-- @param filePath string
-- @return boolean
local function removePathIfExists(filePath)
  local ok = pcall(function()
    fs.rmSync(filePath, { recursive = true, force = true })
  end)

  return ok
end

return {
  writeTextFileIfChanged = writeTextFileIfChanged,
  removeFileIfExists = removeFileIfExists,
  removePathIfExists = removePathIfExists,
}
