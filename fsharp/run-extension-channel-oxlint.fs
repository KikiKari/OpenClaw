// abstraction-provenance: {"artifact_sha256": "ac7dfb0ba3a9a0164f1cfc0e0d310caa76c15c49e108c4ed46e75cc33c247b6b", "source_sha256": "5e6177462ee214d6c01032e76348fbc0bd842b49094564379c0b32443824de08", "target_language": "fsharp"}
// run-extension-channel-oxlint.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-extension-channel-oxlint.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#load "../test/vitest/vitest.channel-paths.fsx"
#load "./lib/run-extension-oxlint.fsx"

Run_extension_oxlint.runExtensionOxlint
    {| roots = Vitest_channel_paths.extensionChannelTestRoots
       toolName = "oxlint-extension-channels"
       lockName = "oxlint-extension-channels"
       tempDirPrefix = "openclaw-extension-channel-oxlint-"
       emptyMessage = "No extension channel files found." |}
