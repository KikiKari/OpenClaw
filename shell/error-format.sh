#!/bin/bash
# abstraction-provenance: {"artifact_sha256": "729676bb9906e7e521f6a4edeed88a8dbc8b40e1a3f91511f6eafe20b6c766f7", "source_sha256": "1e778e500865ec8868f293682d0359358b7999650097c0c5da223bbfb32103c5", "target_language": "shell"}
# error-format.mjs — portiert nach shell
# Quelle: javascript, Manager: error-format.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# formatErrorMessage: Formatiert eine Fehlermeldung.
# Nimmt einen Fehler (oder einen Wert) als Argument entgegen.
# Gibt die formatierte Meldung als Standardausgabe aus.
formatErrorMessage() {
    local error="$1"

    # Prüfen, ob der Fehler ein Objekt ist (simuliert instanceof Error)
    # In Bash ist dies schwierig, wir prüfen auf gängige Eigenschaften.
    if [[ "$error" == *.* ]] && [[ "$error" =~ ^[a-zA-Z0-9_]+$ ]]; then
        # Wenn es wie ein Objekt aussieht (einfache String-Prüfung)
        # Wir versuchen, die 'message' oder 'name' zu extrahieren, falls es ein JSON-ähnlicher String ist,
        # aber da wir nur einen String erwarten, behandeln wir es als String.
        # Die JS-Logik ist: if (error instanceof Error) { return error.message || error.name || "Error"; }
        # In Bash ist dies am besten zu simulieren, indem wir annehmen, dass der Fehler
        # entweder ein String ist oder wir ihn als String behandeln.

        # Wenn wir annehmen, dass der "Error"-Objekt als String übergeben wird,
        # der die Eigenschaften enthält (was in Bash nicht nativ ist),
        # müssen wir uns auf die String-Repräsentation verlassen.
        # Wir simulieren die Logik: wenn es ein "Error"-Objekt ist, nutzen wir Message/Name.
        # Da wir nur Strings in Bash haben, nehmen wir den String selbst und prüfen auf Schlüsselwörter.

        # Wenn der Fehler ein String ist, der eine Nachricht enthält:
        if [[ "$error" == *"message"* || "$error" == *"name"* ]]; then
            # Dies ist eine sehr grobe Simulation. Wir geben den String selbst zurück,
            # da wir keine echte Objekt-Inspektion haben.
            # Wenn wir annehmen, dass der Aufrufer den String der Fehlermeldung übergibt:
            echo "$error"
            return 0
        fi
    fi

    # Wenn es kein "Error"-Objekt ist oder die Prüfung fehlschlägt, behandeln wir es als String.
    # return String(error);
    echo "$error"
}

# Beispielaufrufe (zur Demonstration der Funktionalität)
# echo "--- Test 1: Standard String ---"
# formatErrorMessage "Dies ist eine einfache Fehlermeldung."

# echo -e "\n--- Test 2: Simulierter Fehler (Objekt-ähnlich) ---"
# # Simuliert einen Fehler, der eine Nachricht hat
# formatErrorMessage "Error: Datei nicht gefunden"

# echo -e "\n--- Test 3: Nur Name ---"
# # Simuliert einen Fehler, der nur einen Namen hat
# formatErrorMessage "TypeError"

# echo -e "\n--- Test 4: Null/Leerer Wert ---"
# formatErrorMessage ""
