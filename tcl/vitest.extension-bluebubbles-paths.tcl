#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "a1457d60cb388cd1f2b710c7b30fd0d93fa859b33679d5a8e99fd8b2a514f9e3", "source_sha256": "43f77ac633dfede0da6f52a4c6193b33a3465a1e55bd7195f692c92923b09b75", "target_language": "tcl"}
# vitest.extension-bluebubbles-paths.mjs — portiert nach tcl
# Quelle: javascript, Manager: vitest.extension-bluebubbles-paths.mjs
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

# Port of vitest.extension-bluebubbles-paths.mjs
#
# export const blueBubblesExtensionTestRoots = ["extensions/bluebubbles"];
# export function isBlueBubblesExtensionRoot(root) {
#   return blueBubblesExtensionTestRoots.includes(root);
# }

# export const blueBubblesExtensionTestRoots = ["extensions/bluebubbles"];
set ::blueBubblesExtensionTestRoots [list "extensions/bluebubbles"]

# export function isBlueBubblesExtensionRoot(root) {
#   return blueBubblesExtensionTestRoots.includes(root);
# }
proc isBlueBubblesExtensionRoot {root} {
  if {[lsearch -exact -any -elements $::blueBubblesExtensionTestRoots $root] >= 0} {
    return 1
  }
  return 0
}
