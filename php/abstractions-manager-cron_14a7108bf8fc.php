<?php
// abstraction-provenance: {"artifact_sha256": "5e824f5abfc2d02e737e720b4bc01bb797178327cc8dccab0282221b51d398b0", "source_sha256": "1b01ca0f5943b16d3905faf557953600ee54f15ecf1dc18c1461585eba94d376", "target_language": "php"}
// abstractions-manager-cron.sh — portiert nach php
// Quelle: shell, OpenClaw@gateway1:scripts/abstractions-manager-cron.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
// Setzen der Umgebungsvariablen
putenv('PATH=/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin');

// Laden der Umgebungsvariablen aus der .env-Datei
$envFile = '/home/openclaw/.openclaw/.env';
if (!file_exists($envFile)) {
    fwrite(STDERR, ".env file not found: $envFile\n");
    exit(1);
}

$envContent = file_get_contents($envFile);
$envLines = explode("\n", $envContent);

foreach ($envLines as $line) {
    // Überspringe leere Zeilen und Kommentare
    if (trim($line) === '' || strpos(trim($line), '#') === 0) {
        continue;
    }
    
    // Teile die Zeile am Gleichheitszeichen
    $parts = explode('=', $line, 2);
    if (count($parts) === 2) {
        $key = trim($parts[0]);
        $value = trim($parts[1]);
        
        // Entferne einfache oder doppelte Anführungszeichen am Anfang und Ende
        $value = trim($value, '"\'');
        
        putenv("$key=$value");
    }
}

// Prüfen ob OPENROUTER_API_KEY gesetzt ist
$openrouterApiKey = getenv('OPENROUTER_API_KEY');
if ($openrouterApiKey === false || $openrouterApiKey === '') {
    fwrite(STDERR, "OPENROUTER_API_KEY fehlt\n");
    exit(1);
}

// Setzen des GITHUB_TOKEN (Priorität: GITHUB_TOKEN, GH_TOKEN, GH_ACCESS_TOKEN)
$githubToken = getenv('GITHUB_TOKEN');
if ($githubToken === false || $githubToken === '') {
    $githubToken = getenv('GH_TOKEN');
    if ($githubToken === false || $githubToken === '') {
        $githubToken = getenv('GH_ACCESS_TOKEN');
    }
}
putenv("GITHUB_TOKEN=$githubToken");

// Pfad zur Lock-Datei
$lockFile = '/home/openclaw/.openclaw/locks/abstractions-manager.lock';

// Prüfen ob die Lock-Datei bereits existiert
if (file_exists($lockFile)) {
    // Prüfen ob der Prozess noch läuft
    $lockContent = file_get_contents($lockFile);
    if (!empty($lockContent)) {
        $pid = intval($lockContent);
        if (posix_kill($pid, 0)) {
            // Prozess läuft noch
            fwrite(STDERR, "Another instance is already running\n");
            exit(1);
        }
    }
}

// Erstellen der Lock-Datei mit der aktuellen Prozess-ID
$pid = getmypid();
file_put_contents($lockFile, $pid);

// Registrieren einer Shutdown-Funktion um die Lock-Datei zu entfernen
register_shutdown_function(function() use ($lockFile) {
    if (file_exists($lockFile)) {
        unlink($lockFile);
    }
});

// Pfad zum Python-Skript
$pythonScript = '/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py';

// Argumente für den Python-Aufruf
$args = array_slice($argv, 1);
$cmdArgs = [$pythonScript];
$cmdArgs = array_merge($cmdArgs, $args);

// Ausführen des Python-Skripts
$command = '/usr/bin/python3 ' . implode(' ', array_map('escapeshellarg', $cmdArgs));
$returnCode = 0;

passthru($command, $returnCode);

exit($returnCode);
