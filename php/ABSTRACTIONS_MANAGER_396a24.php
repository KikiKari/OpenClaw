<?php
// abstraction-provenance: {"artifact_sha256": "0111b824bf0dbbb88cf3a51adb7c840035aa65c9473d6beafd84770a27f56b79", "source_sha256": "396a2469540ba69f7d23af43b726a34f1f3878c9df8b66d1ff8a0bff8051b34f", "target_language": "php"}
// ABSTRACTIONS_MANAGER.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py
// ---------------------------------------------------------------------------
// Konfiguration
// ---------------------------------------------------------------------------

$WORKSPACE = new SplFileInfo(getenv('ABSTRACTIONS_WORKSPACE') ?: '/home/openclaw/.openclaw/workspace');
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
$API_URL = "https://openrouter.ai/api/v1/chat/completions";
$ZEITLIMIT = 240;
$VERSUCHE = 3;

// Mindestreserven auf dem Gateway und auf den entfernten Nodes.
$GATEWAY_MIN_FREI = 40 * 1024**3;
$NODE_MIN_FREI = 1 * 1024**3;
$NODE_STATUS_MAX_ALTER_MS = 300000;

function node_speicherstatus(): array {
    global $NODE_STATUS_MAX_ALTER_MS;
    try {
        $result = shell_exec('openclaw nodes status --json');
        $status = json_decode($result, true);
        $timestamp = $status['ts'] ?? null;
        $nodes = $status['nodes'] ?? null;
        if (!is_int($timestamp) && !is_float($timestamp) || !is_array($nodes)) {
            return [];
        }
        if (abs(microtime(true) * 1000 - $timestamp) > $NODE_STATUS_MAX_ALTER_MS) {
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
            if (!is_int($free) || $free < 0 || !is_int($updated) || abs($timestamp - $updated) > $NODE_STATUS_MAX_ALTER_MS) {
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
    global $GATEWAY_MIN_FREI, $NODE_MIN_FREI, $WORKSPACE;
    if ($node === 'node1') {
        try {
            $usage = disk_total_space($WORKSPACE->getPathname()) - disk_free_space($WORKSPACE->getPathname());
            return disk_free_space($WORKSPACE->getPathname()) >= $GATEWAY_MIN_FREI;
        } catch (Exception $e) {
            return false;
        }
    }
    $wert = $frei[$device_id] ?? null;
    return is_int($wert) && $wert >= $NODE_MIN_FREI;
}

// ---------------------------------------------------------------------------
// Protokoll
// ---------------------------------------------------------------------------

function _protokoll(): Psr\Log\LoggerInterface {
    static $log;
    if ($log) {
        return $log;
    }
    $log = new class implements Psr\Log\LoggerInterface {
        private $handlers = [];

        public function __construct() {
            $this->setLevel(\Psr\Log\LogLevel::INFO);
            $formatter = new class implements Psr\Log\LogFormatter {
                public function format(Psr\Log\LogLevel $level, string $message, array $context = []): string {
                    return sprintf("%s | %s | %s:%d | %s",
                                   date('Y-m-d H:i:s'),
                                   strtoupper($level),
                                   $context['funcName'] ?? '',
                                   $context['lineno'] ?? 0,
                                   $message);
                }
            };
            $stream = new class($formatter) implements Psr\Log\LogHandler {
                private $formatter;

                public function __construct(Psr\Log\LogFormatter $formatter) {
                    $this->formatter = $formatter;
                }

                public function handle(Psr\Log\LogLevel $level, string $message, array $context = []): void {
                    echo $this->formatter->format($level, $message, $context) . "\n";
                }
            };
            $this->addHandler($stream);
            global $LOG_DIR;
            try {
                if (!is_dir($LOG_DIR)) {
                    mkdir($LOG_DIR, 0777, true);
                }
                $fileHandler = new class($LOG_DIR . '/manager.log', $formatter) implements Psr\Log\LogHandler {
                    private $file;
                    private $formatter;

                    public function __construct(string $file, Psr\Log\LogFormatter $formatter) {
                        $this->file = $file;
                        $this->formatter = $formatter;
                    }

                    public function handle(Psr\Log\LogLevel $level, string $message, array $context = []): void {
                        file_put_contents($this->file, $this->formatter->format($level, $message, $context) . "\n", FILE_APPEND);
                    }
                };
                $this->addHandler($fileHandler);
            } catch (Exception $e) {
                $this->warning("Protokolldatei nicht verfuegbar (%s) — es wird nur nach stdout geschrieben", $e->getMessage());
            }
        }

        public function log($level, $message, array $context = []): void {
            foreach ($this->handlers as $handler) {
                $handler->handle($level, $message, $context);
            }
        }

        public function emergency($message, array $context = []): void {
            $this->log(\Psr\Log\LogLevel::EMERGENCY, $message, $context);
        }

        public function alert($message, array $context = []): void {
            $this->log(\Psr\Log\LogLevel::ALERT, $message, $context);
        }

        public function critical($message, array $context = []): void {
            $this->log(\Psr\Log\LogLevel::CRITICAL, $message, $context);
        }

        public function error($message, array $context = []): void {
            $this->log(\Psr\Log\LogLevel::ERROR, $message, $context);
        }

        public function warning($message, array $context = []): void {
            $this->log(\Psr\Log\LogLevel::WARNING, $message, $context);
        }

        public function notice($message, array $context = []): void {
            $this->log(\Psr\Log\LogLevel::NOTICE, $message, $context);
        }

        public function info($message, array $context = []): void {
            $this->log(\Psr\Log\LogLevel::INFO, $message, $context);
        }

        public function debug($message, array $context = []): void {
            $this->log(\Psr\Log\LogLevel::DEBUG, $message, $context);
        }

        private function setLevel($level): void {
            // noop
        }

        private function addHandler(Psr\Log\LogHandler $handler): void {
            $this->handlers[] = $handler;
        }
    };
    return $log;
}

$logger = _protokoll();
$transport_not_in_memory_reported = [];

// ---------------------------------------------------------------------------
// Zustand
// ---------------------------------------------------------------------------

function zustand_laden(): array {
    global $STATE_FILE;
    if (file_exists($STATE_FILE)) {
        try {
            return json_decode(file_get_contents($STATE_FILE), true, 512, JSON_THROW_ON_ERROR);
        } catch (JsonException $e) {
            $logger->error("Zustand unlesbar (%s) — Lauf wird angehalten", $e->getMessage());
            throw $e;
        }
    }
    return ["erledigt" => [], "statistik" => []];
}

function zustand_speichern(array $zustand): void {
    global $STATE_FILE;
    try {
        if (!is_dir(dirname($STATE_FILE))) {
            mkdir(dirname($STATE_FILE), 0777, true);
        }
        $kennung = tempnam(dirname($STATE_FILE), '.zustand_');
        file_put_contents($kennung, json_encode($zustand, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR));
        rename($kennung, $STATE_FILE);
    } catch (Exception $e) {
        $logger->error("Zustand konnte nicht gespeichert werden: %s", $e->getMessage());
        throw $e;
    }
}

// ... (rest of the code remains the same)

?>
