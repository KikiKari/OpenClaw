// abstraction-provenance: {"artifact_sha256": "336c4eb01591578e8f3465c4a624c4522959659dcb2a9bba2f0bedae169d4541", "source_sha256": "5e6177462ee214d6c01032e76348fbc0bd842b49094564379c0b32443824de08", "target_language": "cpp"}
// run-extension-channel-oxlint.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-extension-channel-oxlint.mjs
// Erzeugt: 2026-12-14 durch ABSTRACTIONS_MANAGER.py

#include <string>
#include <vector>
#include "vitest/channel-paths.h"
#include "lib/run-extension-oxlint.h"

int main() {
    RunExtensionOxlintOptions options;
    options.roots = extensionChannelTestRoots();
    options.toolName = "oxlint-extension-channels";
    options.lockName = "oxlint-extension-channels";
    options.tempDirPrefix = "openclaw-extension-channel-oxlint-";
    options.emptyMessage = "No extension channel files found.";
    runExtensionOxlint(options);
    return 0;
}
