# abstraction-provenance: {"artifact_sha256": "49f23dc06b339ca077ab6280e8b026c1152f07e8d06665b79141d82c65209640", "source_sha256": "a8f632b705e82ee3f3dfc00972780ca43fc083d62c1b5cbe9de55545118c0768", "target_language": "powershell"}
# import-linear-openclaw-key.py — portiert nach powershell
# Quelle: python, Manager: import-linear-openclaw-key.py
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

$env:IMPORT_LINEAR_OPENCLAW = $args[0]
if ($env:IMPORT_LINEAR_OPENCLAW -notmatch '^lin_api_') { exit 1 }
& openclaw secrets store set LINEAR_OPENCLAW_API --kind secret --allow-host api.linear.app --value-file -
exit $?
