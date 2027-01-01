#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "3781be525c5762b3b83a30b33203a131655f8ff0c2c1e144551de9a5e7819d62", "source_sha256": "43f77ac633dfede0da6f52a4c6193b33a3465a1e55bd7195f692c92923b09b75", "target_language": "powershell"}
# vitest.extension-bluebubbles-paths.mjs — portiert nach powershell
# Quelle: javascript, Manager: vitest.extension-bluebubbles-paths.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

$blueBubblesExtensionTestRoots = @("extensions/bluebubbles")

function isBlueBubblesExtensionRoot {
    param(
        [string]$root
    )

    return [bool]($blueBubblesExtensionTestRoots -ccontains $root)
}

Export-ModuleMember -Function isBlueBubblesExtensionRoot -Variable blueBubblesExtensionTestRoots
