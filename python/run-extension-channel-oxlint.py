#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "40511b22ffc719f3c0f104af0c0dc04e6887b5187438fa2310ec342d0578ebca", "source_sha256": "5e6177462ee214d6c01032e76348fbc0bd842b49094564379c0b32443824de08", "target_language": "python"}
# run-extension-channel-oxlint.mjs — portiert nach python
# Quelle: javascript, Manager: run-extension-channel-oxlint.mjs
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

from ..test.vitest.vitest_channel_paths import extension_channel_test_roots
from .lib.run_extension_oxlint import run_extension_oxlint

run_extension_oxlint({
    "roots": extension_channel_test_roots,
    "toolName": "oxlint-extension-channels",
    "lockName": "oxlint-extension-channels",
    "tempDirPrefix": "openclaw-extension-channel-oxlint-",
    "emptyMessage": "No extension channel files found.",
})
