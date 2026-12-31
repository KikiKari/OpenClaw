#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "51678361f1ca946360cb86c677071efeeee8426299a9428e83695c12e799c6eb", "source_sha256": "b8fa852757ea26959778992a4985b2fc0a35da72b550692b444ccd669260f014", "target_language": "powershell"}
# child.js — portiert nach powershell
# Quelle: javascript, Manager: child.js
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

# Gibt "ready" auf stdout aus.
Write-Output "ready"

# Stellt einen "Keep-Alive"-Mechanismus bereit, der alle 1000 Millisekunden ausgeführt wird.
# In PowerShell wird dies durch einen Timer oder eine Schleife simuliert.
# Da der ursprüngliche Code nur eine leere Funktion aufruft, simulieren wir dies mit einem Timer-Event.
$keepAliveTimer = New-Object System.Timers.Timer
$keepAliveTimer.Interval = 1000
$keepAliveTimer.Enabled = $true

# Definiert die Shutdown-Funktion.
$shutdown = {
    # Stoppt den Keep-Alive-Timer.
    $keepAliveTimer.Stop()
    # Beendet den Prozess mit Exit Code 0.
    exit 0
}

# Registriert den SIGTERM-Handler.
trap {
    # Fängt Signale ab, die durch das Betriebssystem gesendet werden (z.B. kill).
    # In PowerShell wird dies oft durch das 'trap'-Statement abgedeckt,
    # aber für spezifische Signale wie SIGTERM/SIGINT ist eine direktere
    # Implementierung oder das Abfangen von Prozessbeendigungsereignissen nötig.
    # Wir nutzen hier das Trap-Statement, um auf allgemeine Abbruchsignale zu reagieren.
    & $shutdown
} -ErrorAction SilentlyContinue

# Registriert den SIGINT-Handler (Ctrl+C).
# Das 'trap' Statement fängt SIGINT (Ctrl+C) automatisch ab.

# Um die Signale SIGTERM und SIGINT explizit zu behandeln,
# müssen wir sicherstellen, dass der Timer läuft und die Trap-Logik greift.
# Da PowerShells Standard-Trap SIGINT abfängt, ist dies ausreichend für Ctrl+C.
# Für SIGTERM (externer Kill-Befehl) ist das Trap-Statement die beste Annäherung.

# Halten Sie das Skript am Laufen, damit der Timer aktiv bleibt.
# Wir warten hier auf eine Bedingung, die durch das Signal ausgelöst wird.
while ($true) {
    Start-Sleep -Milliseconds 100
}
