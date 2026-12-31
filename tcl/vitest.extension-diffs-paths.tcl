#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "8cd6dea6b57142e1640ad9b5b91fc948ae72ee8a0dd726649312620545bfe0b4", "source_sha256": "772ccf243e38e74e8ff1dae4c030baec55ac363b783f983ab79831585dbefe61", "target_language": "tcl"}
# vitest.extension-diffs-paths.mjs — portiert nach tcl
# Quelle: javascript, Manager: vitest.extension-diffs-paths.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

package require tclcheck

array set diffsExtensionTestRoots {
  extensions/diffs
}

proc isDiffsExtensionRoot {root} {
  if {[info exists diffsExtensionTestRoots($root)]} {
    return 1
  }
  return 0
}
