#!/usr/bin/env tcl8.6
# abstraction-provenance: {"artifact_sha256": "faf776b359278c82d26a2dd3b4b27ef6b8a1f060e3d76a4b836260e535c5db1a", "source_sha256": "67f5a43e1580e431ac428c6eb914514160dc0aa293fafe58bc45178e8821fb38", "target_language": "tcl"}
# vitest.extension-acpx-paths.mjs — portiert nach tcl
# Quelle: javascript, Manager: vitest.extension-acpx-paths.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

set acpxExtensionTestRoots [list "extensions/acpx"]

proc isAcpxExtensionRoot {root} {
    foreach candidate $acpxExtensionTestRoots {
        if {$candidate eq $root} {
            return 1
        }
    }
    return 0
}
