# abstraction-provenance: {"artifact_sha256": "eb86e4819c4e2b8d6fe9b3bd0af0c51a7716e93ea1cf8d26ff4156ece0964255", "source_sha256": "42b79c302b2d495284d996f58f2d470d7b0427409ebaa7acd872d0b9a0c84b90", "target_language": "powershell"}
# test-voicecall-closedloop.mjs — portiert nach powershell
# Quelle: javascript, Manager: test-voicecall-closedloop.mjs
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

# test-voicecall-closedloop.ps1

```powershell
#Requires -Modules Pester
#Requires -Modules PSNode
#Requires -Modules Vitest

$ErrorActionPreference = "Stop"

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$scriptRoot = Resolve-Path $scriptRoot

$node = (Get-Command node -ErrorAction SilentlyContinue).Source
if (-not $node) {
    throw "Node.js is not installed or not on PATH."
}

$pesterConfig = Join-Path $scriptRoot "vitest.config.ts"
if (-not (Test-Path $pesterConfig)) {
    throw "Could not find vitest.config.ts in $scriptRoot."
}

$voiceCallPlugin = Join-Path $scriptRoot "src" "plugins" "voice-call.plugin.test.ts"
if (-not (Test-Path $voiceCallPlugin)) {
    throw "Could not find src/plugins/voice-call.plugin.test.ts in $scriptRoot."
}

$voiceCallManager = Join-Path $scriptRoot "src" "manager.test.ts"
if (-not (Test-Path $voiceCallManager)) {
    throw "Could not find src/manager.test.ts in $scriptRoot."
}

$voiceCallMediaStream = Join-Path $scriptRoot "src" "media-stream.test.ts"
if (-not (Test-Path $voiceCallMediaStream)) {
    throw "Could not find src/media-stream.test.ts in $scriptRoot."
}

$vitest = Join-Path $scriptRoot "node_modules" "vitest" "cli.js"
if (-not (Test-Path $vitest)) {
    $vitest = Join-Path $scriptRoot "node_modules" "vitest" "bin" "vitest.js"
}

$vitestArgs = @(
    "run"
    "--config"
    $pesterConfig
    $voiceCallManager
    $voiceCallMediaStream
    $voiceCallPlugin
    "--maxWorkers=1"
)

Write-Verbose "Running vitest with arguments: $($vitestArgs -join ' ')"

& node $vitest $vitestArgs
```
