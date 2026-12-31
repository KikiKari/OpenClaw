# abstraction-provenance: {"artifact_sha256": "af4b536e4398bd409e3b1cc16549dd7b992256a8092d8eeee01e5869d50b4949", "source_sha256": "1e778e500865ec8868f293682d0359358b7999650097c0c5da223bbfb32103c5", "target_language": "powershell"}
# error-format.mjs — portiert nach powershell
# Quelle: javascript, Manager: error-format.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

function Format-ErrorMessage {
    param(
        [Parameter(Mandatory=$true)]
        [psobject]$Error
    )

    if ($Error -is [System.Exception]) {
        # Gibt die Nachricht des Fehlers zurück, ansonsten den Namen, ansonsten "Error"
        return $Error.Message -or $Error.Name -or "Error"
    }
    # Konvertiert das Objekt in einen String
    return $Error.ToString()
}
