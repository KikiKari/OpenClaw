#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "4c02bac6aca8fd727ce2c82fcabc3fc1f4e37292f13a3a24fa3e8f88ba11dfe7", "source_sha256": "0ec4426382bc82c239305fd5999a9d77ef67a6df6875711878232fe3e680fac7", "target_language": "lua"}
-- run-oxlint.mjs — portiert nach lua
-- Quelle: javascript, Manager: run-oxlint.mjs
-- Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

local spawnSync = require("child_process").spawnSync
local os = require("os")
local package = require("package")

local oxlintPath = os.getenv("OXLINT_PATH") or "./node_modules/.bin/oxlint"

local function acquireLocalHeavyCheckLockSync(cfg)
  local toolName = cfg.toolName
  local cwd = cfg.cwd
  local env = cfg.env

  local lockFile = cwd .. "/.oxlint.lock"
  local lockFileFd, lockFileErr = io.open(lockFile, "a+")
  if not lockFileFd then
    error(lockFileErr, 0)
  end
  local lockFileData = lockFileFd:read("*a")
  lockFileFd:close()

  if lockFileData == nil then
    lockFileData = ""
  end

  if lockFileData == "1" then
    return function() end
  end

  local status, err = os.execute("echo 1 > " .. lockFile)
  if status ~= 0 then
    error(err, 0)
  end
  return function()
    os.execute("echo 0 > " .. lockFile)
  end
end

local function applyLocalOxlintPolicy(args, env)
  local finalArgs = {}
  for _, arg in ipairs(args) do
    table.insert(finalArgs, arg)
  end

  local oxlintPolicy = os.getenv("OXLINT_POLICY") or "default"
  if oxlintPolicy == "none" then
    return finalArgs, env
  end

  local oxlintPolicyFile = os.getenv("OXLINT_POLICY_FILE") or "./oxlint-policy.json"
  local policyFile, policyErr = io.open(oxlintPolicyFile)
  if not policyFile then
    error(policyErr, 0)
  end
  local policyData = policyFile:read("*a")
  policyFile:close()

  local policy = assert(loadstring(policyData))()
  local policyArgs = policy.args or {}
  for _, arg in ipairs(policyArgs) do
    table.insert(finalArgs, arg)
  end

  return finalArgs, env
end

local function releaseLock() end

local function main()
  local args = os.argv
  local env = os.getenv

  local finalArgs, env = applyLocalOxlintPolicy(args, env)
  local oxlintPath = os.getenv("OXLINT_PATH") or "./node_modules/.bin/oxlint"
  local releaseLock = acquireLocalHeavyCheckLockSync({
    cwd = os.getcwd(),
    env = env,
    toolName = "oxlint",
  })

  local result = spawnSync(oxlintPath, finalArgs, {
    stdio = "inherit",
    env = env,
    shell = os.getenv("OS") == "Windows_NT",
  })

  if result.error then
    error(result.error, 0)
  end

  os.exit(result.status or 1)
end

main()
