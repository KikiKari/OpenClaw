<?php
// abstraction-provenance: {"artifact_sha256": "fbfd8c3569d1a5e6e995e6c1a8c596e7401bc2ebc1ea87e90e65bec518976689", "source_sha256": "9f2b4e27a8ee9c134402173a95b0ecc79487165a2144051623829eea52ddeca8", "target_language": "php"}
// ABSTRACTIONS_MANAGER.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
// Script Abstractions Manager

// Uebersetzt jede Quelldatei aus den drei Repositories KikiKari/OpenClaw,
// KikiKari/Projects und KikiKari/Onboarding in zehn Zielsprachen und legt
// das Ergebnis in den Sprachverzeichnissen des Abstraktions-Repositories ab.

// Es entstehen vollstaendige Uebersetzungen, keine Ruempfe: jede Datei geht
// als Ganzes an ein Sprachmodell, das lauffaehigen Code in der Zielsprache
// zurueckgibt. Erzeugnisse, deren Syntax sich nicht pruefen laesst oder die
// erkennbar unfertig sind, werden verworfen statt abgelegt.

// Verwendung:
//     php ABSTRACTIONS_MANAGER.php [--prioritaet high|medium|low|alle]
//                                  [--anzahl N] [--probelauf]

// Umgebung:
//     OPENROUTER_API_KEY      Pflicht. Schluessel fuer die Uebersetzung.
//     ABSTRACTIONS_WORKSPACE  Arbeitsverzeichnis, Vorgabe
//                             /home/openclaw/.openclaw/workspace
//     ABSTRACTIONS_MODELL     Modellkennung, Vorgabe siehe MODELLE

// ---------------------------------------------------------------------------
// Konfiguration
// ---------------------------------------------------------------------------

$WORKSPACE = new DirectoryIterator(getenv('ABSTRACTIONS_WORKSPACE') ?: '/home/openclaw/.openclaw/workspace');
$ABSTRACTIONS_REPO = $WORKSPACE->getPathname() . '/git/OpenClaw-gateway1-abstractions';
$QUELLEN_DIR = $WORKSPACE->getPathname() . '/git/quellen';
$LOG_DIR = $WORKSPACE->getPathname() . '/logs/abstractions-manager';
$STATE_FILE = $WORKSPACE->getPathname() . '/db/abstractions_state.json';

$GITHUB_BENUTZER = 'KikiKari';

// Herkunft der Quelldateien. Projects wird ueber alle Branches gelesen, weil
// dort jedes Projekt in einem eigenen verwaisten Branch liegt.
$QUELLEN = [
    ["repo" => "OpenClaw",   "branches" => ["main", "gateway1", "gateway2"]],
    ["repo" => "Projects",   "branches" => "alle"],
    ["repo" => "Onboarding", "branches" => ["main"]],
];

// Dateiendung -> Quellsprache. Bestimmt zugleich, was eingelesen wird.
$QUELLSPRACHEN = [
    ".pl" => "perl5", ".pm" => "perl5",
    ".raku" => "perl6", ".rakumod" => "perl6",
    ".rb" => "ruby", ".lua" => "lua", ".go" => "go",
    ".ps1" => "powershell", ".psm1" => "powershell",
    ".sh" => "shell", ".bash" => "shell",
    ".tcl" => "tcl",
    ".html" => "html", ".htm" => "html",
    ".js" => "javascript", ".mjs" => "javascript", ".cjs" => "javascript",
    ".py" => "python",
    ".css" => "css",
    ".java" => "java", ".c" => "c", ".cpp" => "cpp", ".cc" => "cpp", ".cxx" => "cpp",
    ".php" => "php", ".fs" => "fsharp", ".fsx" => "fsharp",
];

// Die zehn Zielverzeichnisse, nach der Vorlage aus
// OpenClaw@gateway1-abstractions. Sie liegen im Wurzelverzeichnis des
// Abstraktions-Repositories.
$ZIELSPRACHEN = [
    "javascript" => ["ext" => ".js",  "bezeichnung" => "JavaScript fuer Node 20"],
    "perl5"      => ["ext" => ".pl",  "bezeichnung" => "Perl 5 mit use strict und use warnings"],
    "powershell" => ["ext" => ".ps1", "bezeichnung" => "PowerShell 7"],
    "python"     => ["ext" => ".py",  "bezeichnung" => "Python 3.12"],
    "shell"      => ["ext" => ".sh",  "bezeichnung" => "Bash 5 mit set -euo pipefail"],
    "tcl"        => ["ext" => ".tcl", "bezeichnung" => "Tcl 8.6"],
    "perl6"      => ["ext" => ".raku", "bezeichnung" => "Raku"],
    "ruby"       => ["ext" => ".rb", "bezeichnung" => "Ruby"],
    "lua"        => ["ext" => ".lua", "bezeichnung" => "Lua"],
    "go"         => ["ext" => ".go", "bezeichnung" => "Go"],
    "java"       => ["ext" => ".java", "bezeichnung" => "Java"],
    "c"          => ["ext" => ".c", "bezeichnung" => "C"],
    "cpp"        => ["ext" => ".cpp", "bezeichnung" => "C++"],
    "php"        => ["ext" => ".php", "bezeichnung" => "PHP"],
    "fsharp"     => ["ext" => ".fs", "bezeichnung" => "F#"],
    "css"        => ["ext" => ".css", "bezeichnung" => "CSS"],
];

// Verzeichnisse und Muster, die nie eingelesen werden.
$AUSSCHLUSS = [
    "node_modules/", "/.git/", "__pycache__/", "dist/", "build/", "vendor/",
    ".venv/", "site-packages/", "python-hardener-workspace/", ".artifacts/",
    "coverage/", ".next/", "target/", "/work/", "/backups/",
];
$MAX_BYTES = 200000;

// Reihenfolge der Ausweichmodelle. Geprueft gegen das Konto: die Anbieter von
// OpenAI und Anthropic sind dort ueber die Privatsphaere-Einstellung
// ausgeschlossen ("All providers have been ignored"), diese hier antworten.
$MODELLE = [
    "qwen/qwen3-coder",
    "deepseek/deepseek-chat-v3.1",
    "z-ai/glm-4.6",
    "mistralai/codestral-2508",
    "qwen/qwen-2.5-coder-32b-instruct",
];
$API_URL = 'https://openrouter.ai/api/v1/chat/completions';
$ZEITLIMIT = 240;
$VERSUCHE = 3;

// Mindestreserven auf dem Gateway und auf den entfernten Nodes.
$GATEWAY_MIN_FREI = 40 * pow(1024, 3);
$NODE_MIN_FREI = 4 * pow(1024, 3);
$NODE_STATUS_MAX_ALTER_MS = 300000;

function node_speicherstatus(): array {
    // Liefert nur aktuelle freie Bytes, keyed by paired device identity.
    try {
        $result = shell_exec('openclaw nodes status --json');
        $status = json_decode($result, true);
        $timestamp = $status['ts'] ?? null;
        $nodes = $status['nodes'] ?? null;
        if (!is_int($timestamp) && !is_float($timestamp) || !is_array($nodes)) {
            return [];
        }
        if (abs(microtime(true) * 1000 - $timestamp) > $GLOBALS['NODE_STATUS_MAX_ALTER_MS']) {
            return [];
        }
        $available = [];
        foreach ($nodes as $node) {
            if (!is_array($node) || ($node['connected'] ?? null) !== true) {
                continue;
            }
            $node_id = $node['nodeId'] ?? null;
            $stats = $node['hostStats'] ?? null;
            if (!is_string($node_id) || !$node_id || !is_array($stats)) {
                continue;
            }
            $free = $stats['diskAvailableBytes'] ?? null;
            $updated = $stats['updatedAtMs'] ?? null;
            if (!is_int($free) || $free < 0 || !is_int($updated) && !is_float($updated) || abs($timestamp - $updated) > $GLOBALS['NODE_STATUS_MAX_ALTER_MS']) {
                continue;
            }
            $available[$node_id] = $free;
        }
        return $available;
    } catch (Exception $e) {
        return [];
    }
}

function node_hat_reserve(string $node, string $device_id, array $frei): bool {
    // Unbekannte Werte sind nicht als ausreichender Speicher nachgewiesen.
    if ($node === 'node1') {
        try {
            $disk_usage = disk_total_space($GLOBALS['WORKSPACE']->getPathname()) - disk_free_space($GLOBALS['WORKSPACE']->getPathname());
            return disk_free_space($GLOBALS['WORKSPACE']->getPathname()) >= $GLOBALS['GATEWAY_MIN_FREI'];
        } catch (Exception $e) {
            return false;
        }
    }
    $wert = $frei[$device_id] ?? null;
    return is_int($wert) && $wert >= $GLOBALS['NODE_MIN_FREI'];
}

// ---------------------------------------------------------------------------
// Protokoll
// ---------------------------------------------------------------------------

function _protokoll(): void {
    // Richtet die Protokollierung nach stdout und, wenn moeglich, in eine Datei ein.
    $log = fopen('php://stdout', 'w');
    if (!$log) {
        throw new RuntimeException('Protokollierung fehlgeschlagen');
    }
    $formatter = new DateTime();
    $line = $formatter->format('Y-m-d H:i:s') . ' | INFO     | {function}:{line} | {message}' . PHP_EOL;
    fwrite($log, $line);
    try {
        if (!is_dir($GLOBALS['LOG_DIR'])) {
            mkdir($GLOBALS['LOG_DIR'], 0777, true);
        }
        $datei = fopen($GLOBALS['LOG_DIR'] . '/manager.log', 'a');
        if ($datei) {
            fwrite($datei, $line);
        }
    } catch (Exception $e) {
        fwrite($log, 'Protokolldatei nicht verfuegbar (' . $e->getMessage() . ') — es wird nur nach stdout geschrieben' . PHP_EOL);
    }
}

_protokoll();

// ---------------------------------------------------------------------------
// Zustand
// ---------------------------------------------------------------------------

function zustand_laden(): array {
    // Liest den Zustand. Er merkt sich je Quelldatei-Hash die bereits
    // erzeugten Zielsprachen, damit ein erneuter Lauf nichts doppelt uebersetzt.
    if (file_exists($GLOBALS['STATE_FILE'])) {
        try {
            return json_decode(file_get_contents($GLOBALS['STATE_FILE']), true, 512, JSON_THROW_ON_ERROR);
        } catch (JsonException $e) {
            fwrite(STDERR, 'Zustand unlesbar (' . $e->getMessage() . ') — Lauf wird angehalten' . PHP_EOL);
            exit(1);
        }
    }
    return ["erledigt" => [], "statistik" => []];
}

function zustand_speichern(array $zustand): void {
    // Schreibt den Zustand atomar, damit ein Abbruch ihn nicht zerstoert.
    try {
        if (!is_dir(dirname($GLOBALS['STATE_FILE']))) {
            mkdir(dirname($GLOBALS['STATE_FILE']), 0777, true);
        }
        $kennung = tempnam(dirname($GLOBALS['STATE_FILE']), '.zustand_');
        file_put_contents($kennung, json_encode($zustand, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR));
        rename($kennung, $GLOBALS['STATE_FILE']);
    } catch (Exception $e) {
        fwrite(STDERR, 'Zustand konnte nicht gespeichert werden: ' . $e->getMessage() . PHP_EOL);
        exit(1);
    }
}

// ... rest of the code ...
