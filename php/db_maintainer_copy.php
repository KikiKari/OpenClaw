<?php
// abstraction-provenance: {"artifact_sha256": "9d5c359a616d0be67b72c06a7db08954a58bc0be9d237b9e6725f0d7e7d4b9d2", "source_sha256": "0e331fcce8e53114bd811a13976aac289aa7bb7dfc0cd5e0656ade58fb6555c7", "target_language": "php"}
// db_maintainer_copy.py — portiert nach php
// Quelle: python, OpenClaw@gateway2:db_maintainer_copy.py
// Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py
/**
 * Database Maintainer Sub-Agent
 * Automated database maintenance with 30min checks, hourly backups (3 days retention),
 * band tree command execution for important/openclaw-tree.txt
 */

declare(strict_types=1);

use DateTime;
use DateTimeImmutable;
use DirectoryIterator;
use Exception;
use FilesystemIterator;
use RecursiveDirectoryIterator;
use RecursiveIteratorIterator;
use RuntimeException;

// Konstanten definieren
define('WORKSPACE', __DIR__);
define('DB_DIR', WORKSPACE . '/db');
define('BACKUP_DIR', DB_DIR . '/backups');
define('LOG_DIR', WORKSPACE . '/logs/db-maintainer');
define('IMPORTANT_DIR', WORKSPACE . '/important');

// Verzeichnisse erstellen
@mkdir(BACKUP_DIR, 0755, true);
@mkdir(LOG_DIR, 0755, true);
@mkdir(IMPORTANT_DIR, 0755, true);

/**
 * Einfacher Logger mit Datei-Ausgabe
 */
class Logger
{
    private $logFile;

    public function __construct()
    {
        $today = (new DateTime())->format('Y-m-d');
        $this->logFile = LOG_DIR . '/' . $today . '.log';
    }

    private function log(string $level, string $message): void
    {
        $timestamp = (new DateTime())->format('Y-m-d H:i:s');
        $line = "[{$timestamp}] [{$level}] {$message}";
        echo $line . PHP_EOL;
        
        $dir = dirname($this->logFile);
        if (!is_dir($dir)) {
            mkdir($dir, 0755, true);
        }
        
        file_put_contents($this->logFile, $line . PHP_EOL, FILE_APPEND | LOCK_EX);
    }

    public function info(string $msg): void { $this->log('INFO', $msg); }
    public function warn(string $msg): void { $this->log('WARN', $msg); }
    public function error(string $msg): void { $this->log('ERROR', $msg); }
}

/**
 * Database Maintainer Klasse
 */
class DatabaseMaintainer
{
    private Logger $logger;
    private string $stateFile;
    private int $retentionDays = 3;

    public function __construct()
    {
        $this->logger = new Logger();
        $this->stateFile = DB_DIR . '/maintainer_state.json';
    }

    private function loadState(): array
    {
        if (file_exists($this->stateFile)) {
            $content = file_get_contents($this->stateFile);
            $state = json_decode($content, true);
            return $state ?: [];
        }
        return [
            'last_check' => null,
            'last_backup' => null,
            'last_tree_update' => null,
            'file_hashes' => []
        ];
    }

    private function saveState(array $state): void
    {
        $json = json_encode($state, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES);
        file_put_contents($this->stateFile, $json, LOCK_EX);
    }

    private function getFileHash(string $filepath): ?string
    {
        try {
            if (!is_readable($filepath)) {
                return null;
            }
            return md5_file($filepath);
        } catch (Exception $e) {
            return null;
        }
    }

    private function runTreeCommand(): ?string
    {
        $workspace = WORKSPACE;
        $cmd = "tree -a -L 6 " . escapeshellarg($workspace);
        
        $descriptorspec = [
            0 => ['pipe', 'r'],
            1 => ['pipe', 'w'],
            2 => ['pipe', 'w']
        ];

        $process = proc_open($cmd, $descriptorspec, $pipes, $workspace);
        
        if (!is_resource($process)) {
            $this->logger->error("Konnte tree-Prozess nicht starten");
            return null;
        }

        fclose($pipes[0]);

        $stdout = stream_get_contents($pipes[1]);
        fclose($pipes[1]);

        $stderr = stream_get_contents($pipes[2]);
        fclose($pipes[2]);

        $returnCode = proc_close($process);

        if ($returnCode === 0) {
            $this->logger->info("tree -a -L 6 erfolgreich ausgeführt");
            return $stdout;
        } else {
            $this->logger->error("tree command fehlgeschlagen: {$stderr}");
            return null;
        }
    }

    private function updateTreeFile(?string $treeOutput): bool
    {
        if ($treeOutput === null) {
            return false;
        }

        $treeFile = IMPORTANT_DIR . '/openclaw-tree.txt';
        $header = "# OpenClaw Workspace Tree\n" .
                  "# Generiert: " . (new DateTime())->format(DateTime::ATOM) . "\n" .
                  "# Befehl: tree -a -L 6 " . WORKSPACE . "\n" .
                  "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";

        try {
            $dir = dirname($treeFile);
            if (!is_dir($dir)) {
                mkdir($dir, 0755, true);
            }
            
            file_put_contents($treeFile, $header . $treeOutput, LOCK_EX);
            $this->logger->info("openclaw-tree.txt aktualisiert: {$treeFile}");
            return true;
        } catch (Exception $e) {
            $this->logger->error("Fehler beim Schreiben von openclaw-tree.txt: " . $e->getMessage());
            return false;
        }
    }

    private function scanDocumentations(): array
    {
        $docs = [];
        $patterns = ['*.md', '**/*.md'];

        foreach ($patterns as $pattern) {
            $globPattern = WORKSPACE . '/' . $pattern;
            $files = glob($globPattern, GLOB_BRACE);
            
            if ($files === false) {
                continue;
            }

            foreach ($files as $mdFile) {
                if (!is_file($mdFile) || is_link($mdFile)) {
                    continue;
                }

                $relativePath = $this->getRelativePath($mdFile);
                
                // Ausschließen von db/backups und node_modules
                if (strpos($relativePath, 'db/backups') !== false || strpos($relativePath, 'node_modules') !== false) {
                    continue;
                }

                $docs[] = [
                    'path' => $relativePath,
                    'hash' => $this->getFileHash($mdFile),
                    'mtime' => filemtime($mdFile)
                ];
            }
        }

        return $docs;
    }

    private function getRelativePath(string $absolutePath): string
    {
        $workspace = WORKSPACE;
        if (strpos($absolutePath, $workspace . '/') === 0) {
            return substr($absolutePath, strlen($workspace) + 1);
        }
        return $absolutePath;
    }

    private function checkForChanges(): array
    {
        $state = $this->loadState();
        $currentDocs = $this->scanDocumentations();

        $changes = [];
        $currentHashes = [];

        foreach ($currentDocs as $doc) {
            $path = $doc['path'];
            $currentHashes[$path] = $doc['hash'];

            if (!isset($state['file_hashes'][$path])) {
                $changes[] = "NEW: {$path}";
            } elseif ($state['file_hashes'][$path] !== $doc['hash']) {
                $changes[] = "CHANGED: {$path}";
            }
        }

        // Prüfe auf gelöschte Dateien
        foreach ($state['file_hashes'] as $oldPath => $_) {
            if (!isset($currentHashes[$oldPath])) {
                $changes[] = "DELETED: {$oldPath}";
            }
        }

        return [$changes, $currentHashes];
    }

    private function updateDatabases(): bool
    {
        try {
            $scriptPath = WORKSPACE . '/scripts/update_docs_db.py';
            $cmd = "python3 " . escapeshellarg($scriptPath);
            
            $descriptorspec = [
                0 => ['pipe', 'r'],
                1 => ['pipe', 'w'],
                2 => ['pipe', 'w']
            ];

            $process = proc_open($cmd, $descriptorspec, $pipes, WORKSPACE);
            
            if (!is_resource($process)) {
                $this->logger->error("Konnte update_docs_db.py nicht starten");
                return false;
            }

            fclose($pipes[0]);

            $stdout = stream_get_contents($pipes[1]);
            fclose($pipes[1]);

            $stderr = stream_get_contents($pipes[2]);
            fclose($pipes[2]);

            $returnCode = proc_close($process);

            if ($returnCode === 0) {
                $this->logger->info("docs.db aktualisiert");
                return true;
            } else {
                $this->logger->error("DB-Update fehlgeschlagen: {$stderr}");
                return false;
            }
        } catch (Exception $e) {
            $this->logger->error("DB-Update Exception: " . $e->getMessage());
            return false;
        }
    }

    private function updateTreeDbV2(): bool
    {
        try {
            $scriptPath = WORKSPACE . '/scripts/tree_indexer_v2.py';
            $cmd = "python3 " . escapeshellarg($scriptPath);
            
            $descriptorspec = [
                0 => ['pipe', 'r'],
                1 => ['pipe', 'w'],
                2 => ['pipe', 'w']
            ];

            $process = proc_open($cmd, $descriptorspec, $pipes, WORKSPACE);
            
            if (!is_resource($process)) {
                $this->logger->error("Konnte tree_indexer_v2.py nicht starten");
                return false;
            }

            fclose($pipes[0]);

            $stdout = stream_get_contents($pipes[1]);
            fclose($pipes[1]);

            $stderr = stream_get_contents($pipes[2]);
            fclose($pipes[2]);

            $returnCode = proc_close($process);

            if ($returnCode === 0) {
                $this->logger->info("tree.db v2 aktualisiert");
                return true;
            } else {
                $this->logger->error("Tree-DB v2 fehlgeschlagen: {$stderr}");
                return false;
            }
        } catch (Exception $e) {
            $this->logger->error("Tree-DB v2 Exception: " . $e->getMessage());
            return false;
        }
    }

    private function createBackup(): string
    {
        $timestamp = (new DateTime())->format('Y-m-d_H-i');

        foreach (['docs.db', 'tree.db'] as $dbName) {
            $source = DB_DIR . '/' . $dbName;
            if (file_exists($source)) {
                $backupName = $timestamp . '_' . $dbName . '.bak';
                $backupPath = BACKUP_DIR . '/' . $backupName;
                copy($source, $backupPath);
                $this->logger->info("Backup erstellt: {$backupName}");
            }
        }

        return $timestamp;
    }

    private function cleanupOldBackups(): void
    {
        $cutoff = (new DateTimeImmutable())->modify("-{$this->retentionDays} days");
        $deleted = 0;

        foreach (['docs.db', 'tree.db'] as $dbName) {
            $backupPattern = BACKUP_DIR . '/*_' . $dbName . '.bak';
            $backups = glob($backupPattern);

            if ($backups === false) {
                continue;
            }

            foreach ($backups as $backup) {
                $basename = basename($backup);
                $parts = explode('_', $basename);
                
                if (count($parts) < 2) {
                    $this->logger->warn("Konnte Backup-Datum nicht parsen: {$basename}");
                    continue;
                }

                try {
                    $dateStr = $parts[0];
                    $timeStr = $parts[1];
                    $backupTime = DateTime::createFromFormat('Y-m-d_H-i', $dateStr . '_' . $timeStr);
                    
                    if ($backupTime && $backupTime < $cutoff) {
                        unlink($backup);
                        $deleted++;
                        $this->logger->info("Altes Backup gelöscht: {$basename}");
                    }
                } catch (Exception $e) {
                    $this->logger->warn("Konnte Backup-Datum nicht parsen: {$basename}");
                }
            }
        }

        if ($deleted === 0) {
            $this->logger->info("Keine alten Backups zum Löschen");
        } else {
            $this->logger->info("{$deleted} alte Backups gelöscht (< 3 Tage)");
        }
    }

    public function runCycle(): void
    {
        $this->logger->info(str_repeat('=', 60));
        $this->logger->info("DB MAINTAINER CYCLE START");
        $this->logger->info(str_repeat('=', 60));

        $state = $this->loadState();

        // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        $this->logger->info("Führe tree -a -L 8 aus...");
        $treeOutput = $this->runTreeCommand();
        if ($treeOutput !== null) {
            $this->updateTreeFile($treeOutput);
            $state['last_tree_update'] = (new DateTime())->format(DateTime::ATOM);
        }

        // 2. tree.db aktualisieren (intern v2)
        $this->logger->info("Aktualisiere tree.db v2...");
        $this->updateTreeDbV2();

        // 3. Änderungen prüfen
        $this->logger->info("Prüfe auf Dokumentations-Änderungen...");
        [$changes, $currentHashes] = $this->checkForChanges();

        if (!empty($changes)) {
            $this->logger->info(count($changes) . " Änderungen gefunden:");
            $displayChanges = array_slice($changes, 0, 10);
            foreach ($displayChanges as $change) {
                $this->logger->info("  - {$change}");
            }
            if (count($changes) > 10) {
                $this->logger->info("  ... und " . (count($changes) - 10) . " weitere");
            }

            // 4. docs.db aktualisieren
            $this->logger->info("Aktualisiere docs.db...");
            if ($this->updateDatabases()) {
                $state['last_check'] = (new DateTime())->format(DateTime::ATOM);
                $state['file_hashes'] = $currentHashes;
            }
        } else {
            $this->logger->info("Keine Dokumentations-Änderungen gefunden");
        }

        // 5. Prüfe ob Backup fällig (stündlich)
        $lastBackup = $state['last_backup'] ?? null;
        $doBackup = true;

        if ($lastBackup !== null) {
            try {
                $lastBackupTime = DateTime::createFromFormat(DateTime::ATOM, $lastBackup);
                $now = new DateTimeImmutable();
                $interval = $now->diff($lastBackupTime);
                $hours = $interval->h + ($interval->days * 24);
                $doBackup = $hours >= 1;
            } catch (Exception $e) {
                $doBackup = true;
            }
        }

        if ($doBackup) {
            $this->logger->info("Erstelle stündliches Backup...");
            $this->createBackup();
            $state['last_backup'] = (new DateTime())->format(DateTime::ATOM);

            // 6. Alte Backups aufräumen (3 Tage Retention)
            $this->logger->info("Räume alte Backups auf (3 Tage Retention)...");
            $this->cleanupOldBackups();
        } else {
            $this->logger->info("Backup nicht nötig (letztes < 1h)");
        }

        $this->saveState($state);

        $this->logger->info(str_repeat('=', 60));
        $this->logger->info("DB MAINTAINER CYCLE END");
        $this->logger->info(str_repeat('=', 60));
    }
}

/**
 * Hauptfunktion
 */
function main(): void
{
    $maintainer = new DatabaseMaintainer();

    try {
        $maintainer->runCycle();
    } catch (Exception $e) {
        $maintainer->logger->error("CRITICAL ERROR: " . $e->getMessage());
        exit(1);
    }
}

main();
