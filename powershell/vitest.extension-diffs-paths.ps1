# abstraction-provenance: {"artifact_sha256": "ade24634a0eeff5380ec5b51bef0b7127bdd1ae081b3546cac6457aef195eb82", "source_sha256": "772ccf243e38e74e8ff1dae4c030baec55ac363b783f983ab79831585dbefe61", "target_language": "powershell"}
# vitest.extension-diffs-paths.mjs — portiert nach powershell
# Quelle: javascript, Manager: vitest.extension-diffs-paths.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

# PowerShell 7

```powershell
$diffsExtensionTestRoots = @("extensions/diffs")

function Is-DiffsExtensionRoot {
    [Parameter(Mandatory = $true)]
    [string]$Root

    return $diffsExtensionTestRoots -contains $Root
}
```
