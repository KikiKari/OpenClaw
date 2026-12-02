<?php
// abstraction-provenance: {"artifact_sha256": "ed52bf53352dee0bd2b8ac59ac1dceeeba57ba2edf6ec7fe986c9b3e7380e1dd", "source_sha256": "a31945a81504b911c77559a9bed77b74bf3d3be4f62892c7c85a3398598ddd53", "target_language": "php"}
// db_maintainer_mod.py — portiert nach php
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_mod.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

/*
 * Database Maintainer Sub-Agent
 * Automatisierte Datenbank-Wartung mit 30-Minuten-Pruefungen, stuendlichen Backups
 * (3 Tage Aufbewahrung), band-tree-Befehlausfuehrung fuer important/openclaw-tree.txt
 */

define('WORKSPACE', '/workspace');
define('DB_DIR', WORKSPACE . '/db');
define('BACKUP_DIR', DB_DIR . '/backups');
define('LOG_DIR', WORKSPACE . '/logs/db-maintainer');
define('IMPORTANT_DIR', WORKSPACE . '/important');

// Verzeichnisse erstellen
@mkdir(BACKUP_DIR, 0777, true);
@mkdir(LOG_DIR, 0777, true);
@mkdir(IMPORTANT_DIR, 0777, true);

class Logger
{
    /** Einfacher Logger mit Datei-Ausgabe */
    private string $logFile;

    public function __construct()
    {
        $today = (new DateTimeImmutable())->format('Y-m-d');
        $this->logFile = LOG_DIR . '/' . $today . '.log';
    }

    public function log(string $level, string $message): void
    {
        $timestamp = (new DateTimeImmutable())->format('Y-m-d H:i:s');
        $line = '[' . $timestamp . '] [' . $level . '] ' . $message;
        echo $line . PHP_EOL;
        file_put_contents($this->logFile, $line . PHP_EOL, FILE_APPEND | LOCK_EX);
    }
}

class DatabaseMaintainer
{
    private Logger $logger;
    private int $backupRetentionDays = 3;
    private int $checkIntervalSeconds = 1800;   // 30 Minuten
    private int $backupIntervalSeconds = 3600;  // 1 Stunde

    public function __construct(Logger $logger)
    {
        $this->logger = $logger;
    }

    /** Alle Datenbankdateien im DB-Verzeichnis ermitteln */
    public function listDatabases(): array
    {
        $files = glob(DB_DIR . '/*.db');
        if ($files === false) {
            return [];
        }
        sort($files);
        return $files;
    }

    /** Integritaetspruefung aller Datenbanken */
    public function checkDatabases(): void
    {
        $databases = $this->listDatabases();
        if ($databases === []) {
            $this->logger->log('WARN', 'Keine Datenbanken zum Pruefen gefunden');
            return;
        }

        foreach ($databases as $db) {
            $name = basename($db);
            try {
                $pdo = new PDO('sqlite:' . $db);
                $pdo->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
                $result = $pdo->query('PRAGMA integrity_check')->fetchColumn();
                $pdo = null;

                if ($result === 'ok') {
                    $this->logger->log('INFO', 'Integritaetspruefung OK: ' . $name);
                } else {
                    $this->logger->log(
                        'ERROR',
                        'Integritaetspruefung fehlgeschlagen: ' . $name . ' (' . (string) $result . ')'
                    );
                }
            } catch (Throwable $e) {
                $this->logger->log('ERROR', 'Pruefung fehlgeschlagen: ' . $name . ': ' . $e->getMessage());
            }
        }
    }

    /** Stuendliches Backup aller Datenbanken */
    public function backupDatabases(): void
    {
        $databases = $this->listDatabases();
        if ($databases === []) {
            $this->logger->log('WARN', 'Keine Datenbanken zum Sichern gefunden');
            return;
        }

        $stamp = (new DateTimeImmutable())->format('Ymd_His');

        foreach ($databases as $db) {
            $target = BACKUP_DIR . '/' . basename($db) . '.' . $stamp . '.bak';
            try {
                if (!@copy($db, $target)) {
                    throw new RuntimeException('Kopieren fehlgeschlagen');
                }
                $hash = hash_file('sha256', $target);
                $this->logger->log(
                    'INFO',
                    'Backup erstellt: ' . basename($target) . ' (sha256=' . $hash . ')'
                );
            } catch (Throwable $e) {
                $this->logger->log(
                    'ERROR',
                    'Backup fehlgeschlagen: ' . basename($db) . ': ' . $e->getMessage()
                );
            }
        }
    }

    /** Backups aelter als die Aufbewahrungsfrist entfernen */
    public function cleanupOldBackups(): void
    {
        $threshold = time() - ($this->backupRetentionDays * 86400);
        $files = glob(BACKUP_DIR . '/*.bak');
        if ($files === false) {
            $files = [];
        }

        $removed = 0;
        foreach ($files as $file) {
            $mtime = @filemtime($file);
            if ($mtime !== false && $mtime < $threshold) {
                if (@unlink($file)) {
                    $removed++;
                }
            }
        }

        $this->logger->log(
            'INFO',
            $removed . ' alte Backups entfernt (Aufbewahrung: ' . $this->backupRetentionDays . ' Tage)'
        );
    }

    /** band-tree-Befehl ausfuehren und Ergebnis in important/openclaw-tree.txt schreiben */
    public function runTreeCommand(): void
    {
        if (!is_dir(IMPORTANT_DIR)) {
            @mkdir(IMPORTANT_DIR, 0777, true);
        }

        $target = IMPORTANT_DIR . '/openclaw-tree.txt';
        $output = $this->captureTree(WORKSPACE);

        if ($output === null) {
            $this->logger->log('WARN', 'band tree nicht verfuegbar, verwende interne Baumausgabe');
            $output = WORKSPACE . PHP_EOL . $this->buildTree(WORKSPACE);
        }

        if (@file_put_contents($target, $output) === false) {
            $this->logger->log('ERROR', 'Baumstruktur konnte nicht geschrieben werden: ' . $target);
            return;
        }

        $this->logger->log('INFO', 'Baumstruktur geschrieben: ' . $target);
    }

    /** band tree ausfuehren; null bei Fehler */
    private function captureTree(string $path): ?string
    {
        $command = 'band tree ' . escapeshellarg($path) . ' 2>/dev/null';
        $lines = [];
        $exitCode = 0;
        @exec($command, $lines, $exitCode);

        if ($exitCode !== 0 || $lines === []) {
            return null;
        }

        return implode(PHP_EOL, $lines) . PHP_EOL;
    }

    /** Interne Baumausgabe als Ersatz fuer band tree */
    private function buildTree(string $root, string $prefix = ''): string
    {
        $entries = @scandir($root);
        if ($entries === false) {
            return '';
        }

        $entries = array_values(array_filter(
            $entries,
            static fn (string $entry): bool => $entry !== '.' && $entry !== '..'
        ));
        sort($entries);

        $out = '';
        $count = count($entries);

        foreach ($entries as $index => $entry) {
            $full = rtrim($root, '/') . '/' . $entry;
            $isLast = ($index === $count - 1);
            $out .= $prefix . ($isLast ? '└── ' : '├── ') . $entry . PHP_EOL;

            if (is_dir($full) && !is_link($full)) {
                $out .= $this->buildTree($full, $prefix . ($isLast ? '    ' : '│   '));
            }
        }

        return $out;
    }

    /** Einmaliger Wartungslauf */
    public function runOnce(): void
    {
        $this->logger->log('INFO', 'Einmaliger Wartungslauf gestartet');
        $this->checkDatabases();
        $this->backupDatabases();
        $this->cleanupOldBackups();
        $this->runTreeCommand();
        $this->logger->log('INFO', 'Einmaliger Wartungslauf beendet');
    }

    /** Endlosschleife: 30-Minuten-Pruefungen, stuendliche Backups */
    public function run(): void
    {
        $this->logger->log('INFO', 'Database Maintainer gestartet');

        $lastCheck = 0;
        $lastBackup = 0;

        while (true) {
            $now = time();

            if ($now - $lastCheck >= $this->checkIntervalSeconds) {
                $this->logger->log('INFO', 'Starte 30-Minuten-Pruefung');
                $this->checkDatabases();
                $lastCheck = $now;
            }

            if ($now - $lastBackup >= $this->backupIntervalSeconds) {
                $this->logger->log('INFO', 'Starte stuendliches Backup');
                $this->backupDatabases();
                $this->cleanupOldBackups();
                $this->runTreeCommand();
                $lastBackup = $now;
            }

            sleep(60);
        }
    }
}

$logger = new Logger();
$maintainer = new DatabaseMaintainer($logger);

$arguments = $argv ?? [];
if (in_array('--once', $arguments, true)) {
    $maintainer->runOnce();
} else {
    $maintainer->run();
}
