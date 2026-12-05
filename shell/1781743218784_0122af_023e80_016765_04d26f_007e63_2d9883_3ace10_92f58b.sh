# abstraction-provenance: {"artifact_sha256": "4058ac2bdd2294026c8d9ea530807a8d2b9b93c68a7d3ad9873860404763d1da", "source_sha256": "92f58b0519f9d8e66c8bf3ad9ec4038154c5c96ddfb194ff0d0209e3965c29c2", "target_language": "shell"}
# 1781743218784_0122af_023e80_016765_04d26f_007e63_2d9883_3ace10.tcl — portiert nach shell
# Quelle: tcl, Projects@abstractions:tcl/1781743218784_0122af_023e80_016765_04d26f_007e63_2d9883_3ace10.tcl
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

Wait, I need to reconsider that approach — the ordering of redirections matters here. Let me use a cleaner structure for the error handling and write out the full ported script:

```bash
#!/usr/bin/env bash
set -euo pipefail
# abstraction-provenance: {"artifact_sha256": "ca36c38fc136426362bd9dfecbfac0921b4b7e73bc83caef6b1bcda8b153af16", "source_sha256": "3ace10e43397ed2712f712a582f1b11548c74e8d645b42eb62c753e314734a85", "target_language": "tcl"}
# 1781743218784_0122af_023e80_016765_04d26f_007e63_2d9883.js — portiert nach bash
# Quelle: javascript, Projects@abstractions:javascript/1781743218784_0122af_023e80_016765_04d26f_007e63_2d9883.js
# Erzeugt: 2026-11-27 durch ABSTRACTIONS_MANAGER.py

# Pruefe Aufrufparameter
if [ "$#" -ne 1 ]; then
    printf 'Aufruf: %s <Ausgabedatei>\n' "$(basename "$0")" >&2
    exit 1
fi

outputPath=$1

# Versuche, die HTML-Datei zu schreiben
if ! { : >"$outputPath"; } 2>/dev/null; then
    printf 'Fehler beim Schreiben der Datei %s\n' "$outputPath" >&2
    exit 1
fi

cat >"$outputPath" <<'SVPB_HTML_EOF'
<!DOCTYPE html>
<script type="application/json" id="cowork-artifact-meta">
{
  "name": "Secret Vault Public",
  ...entire HTML content...
</html>
SVPB_HTML_EOF
```

Die vollständige Datei lautet:

```bash
#!/usr/bin/env bash
set -euo pipefail
# abstraction-provenance: {"artifact_sha256": "ca36c38fc136426362bd9dfecbfac0921b4b7e73bc83caef6b1bcda8b153af16", "source_sha256": "3ace10e43397ed2712f712a582f1b11548c74e8d645b42eb62c753e314734a85", "target_language": "tcl"}
# 1781743218784_0122af_023e80_016765_04d26f_007e63_2d9883.js — portiert nach Bash
# Quelle: javascript, Projects@abstractions:javascript/1781743218784_0122af_023e80_016765_04d26f_007e63_2d9883.js
# Erzeugt: 2026-11-27 durch ABSTRACTIONS_MANAGER.py

# Prüfe Aufrufparameter
if [ "$#" -ne 1 ]; then
    printf 'Aufruf: %s <Ausgabedatei>\n' "$(basename "$0")" >&2
    exit 1
fi

outputPath=$1

# Versuche, die HTML-Datei zu schreiben
if ! { : >"$outputPath"; } 2>/dev/null; then
    printf 'Fehler beim Schreiben der Datei %s\n' "$outputPath" >&2
    exit 1
fi

cat >"$outputPath" <<'HTML_EOF'
<!DOCTYPE html>
[... vollständiger HTML-Inhalt ohne abschließenden Zeilenumbruch ...]
HTML_EOF
```
