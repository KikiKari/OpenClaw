<?php
// abstraction-provenance: {"artifact_sha256": "af254fb67cdce7fc63fbc7811166be156355065a9c2ff847e9b5e3a1342ad3cc", "source_sha256": "1d99e732c8cf55678334e740a059dc0c89a67c6ac733361e0ea1ea7b4e2de14f", "target_language": "php"}
// db_maintainer_runner.py — portiert nach php
// Quelle: python, OpenClaw@gateway2:db_maintainer_runner.py
// Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py
/**
 * Database Maintainer Sub-Agent (Sandbox Edition)
 * Geklont/modifiziert für Sandbox-Ausführung mit find-fallback.
 */

declare(strict_types=1);

use DateTime;
use DateTimeImmutable;
use DirectoryIterator;
use Exception;
use SplFileInfo;

define('WORKSPACE', '/workspace');
define('DB_DIR', WORKSPACE . '/db');
define('BACKUP_DIR', DB_DIR . '/backups');
define('LOG_DIR', WORKSPACE . '/logs/db-maintainer');
define('IMPORTANT_DIR', WORKSPACE . '/important');

// Verzeichnisse erstellen
@mkdir(BACKUP_DIR, 0755, true);
@mkdir(LOG_DIR, 0755, true);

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
        file_put_contents($this->logFile, $line . PHP_EOL, FILE_APPEND | LOCK_EX);
    }

    public function info(string $msg): void { $this->log('INFO', $msg); }
    public function warn(string $msg): void { $this->log('WARN', $msg); }
    public function error(string $msg): void { $this->log('ERROR', $msg); }
}

class DatabaseMaintainer
{
    private $logger;
    private $stateFile;
    private $retentionDays = 3;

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
            return is_array($state) ? $state : [];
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
        file_put_contents($this->stateFile, json_encode($state, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES), LOCK_EX);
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
        // Versuche zuerst tree
        try {
            $descriptorSpec = [
                0 => ['pipe', 'r'],
                1 => ['pipe', 'w'],
                2 => ['pipe', 'w']
            ];
            $process = proc_open(['tree', '-a', '-L', '6', WORKSPACE], $descriptorSpec, $pipes);
            if (is_resource($process)) {
                fclose($pipes[0]);
                $stdout = stream_get_contents($pipes[1]);
                fclose($pipes[1]);
                $stderr = stream_get_contents($pipes[2]);
                fclose($pipes[2]);
                $exitCode = proc_close($process);
                if ($exitCode === 0) {
                    $this->logger->info("tree -a -L 6 erfolgreich");
                    return $stdout;
                }
            }
        } catch (Exception $e) {
            // tree nicht verfügbar oder Fehler
        }

        // Fallback: find
        $this->logger->info("tree nicht verfuegbar, verwende find-fallback");
        try {
            $cmd = sprintf(
                'find %s -maxdepth 6 -not -path "*/node_modules/*" -not -path "*/.git/*" -not -path "*/db/backups/*" 2>/dev/null',
                escapeshellarg(WORKSPACE)
            );
            $output = shell_exec($cmd);
            if ($output === false) {
                return null;
            }
            $lines = array_filter(array_map('trim', explode("\n", trim($output))));
            $lines = array_values($lines);
            sort($lines);
            $resultLines = [];
            foreach ($lines as $line) {
                $rel = str_replace(WORKSPACE . '/', '', $line);
                if ($rel === '') {
                    continue;
                }
                $depth = substr_count($rel, '/');
                $indent = str_repeat('    ', $depth);
                $name = basename($rel);
                $prefix = $depth > 0 ? '├── ' : '';
                $resultLines[] = $indent . $prefix . $name;
            }
            return implode("\n", $resultLines);
        } catch (Exception $e) {
            $this->logger->error("find-fallback Exception: " . $e->getMessage());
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
                  "# Befehl: tree -a -L 6 " . WORKSPACE . " (find-fallback)\n" .
                  "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";

        try {
            file_put_contents($treeFile, $header . $treeOutput);
            $this->logger->info("openclaw-tree.txt aktualisiert: " . $treeFile);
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
        $iterator = new RecursiveDirectoryIterator(WORKSPACE, RecursiveDirectoryIterator::SKIP_DOTS);
        $filter = new RecursiveIteratorIterator($iterator, RecursiveIteratorIterator::SELF_FIRST);

        foreach ($filter as $file) {
            /** @var SplFileInfo $file */
            if (!$file->isFile() || $file->isLink()) {
                continue;
            }
            $path = $file->getPathname();
            $relPath = str_replace(WORKSPACE . '/', '', $path);
            if (strpos($relPath, 'db/backups') !== false ||
                strpos($relPath, 'node_modules') !== false ||
                strpos($relPath, '.openclaw/sandbox-skills') !== false) {
                continue;
            }
            if (pathinfo($path, PATHINFO_EXTENSION) === 'md') {
                $docs[] = [
                    'path' => $relPath,
                    'hash' => $this->getFileHash($path),
                    'mtime' => $file->getMTime()
                ];
            }
        }

        // Glob für *.md im Root
        $rootFiles = glob(WORKSPACE . '/*.md');
        if ($rootFiles !== false) {
            foreach ($rootFiles as $file) {
                $relPath = str_replace(WORKSPACE . '/', '', $file);
                if (strpos($relPath, 'db/backups') === false &&
                    strpos($relPath, 'node_modules') === false &&
                    strpos($relPath, '.openclaw/sandbox-skills') === false) {
                    $exists = false;
                    foreach ($docs as $doc) {
                        if ($doc['path'] === $relPath) {
                            $exists = true;
                            break;
                        }
                    }
                    if (!$exists) {
                        $docs[] = [
                            'path' => $relPath,
                            'hash' => $this->getFileHash($file),
                            'mtime' => filemtime($file)
                        ];
                    }
                }
            }
        }

        return $docs;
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
            $updateScript = WORKSPACE . '/scripts/update_docs_db.py';
            if (!file_exists($updateScript)) {
                $this->logger->warn("update_docs_db.py nicht gefunden: {$updateScript}");
                return false;
            }
            $descriptorSpec = [
                0 => ['pipe', 'r'],
                1 => ['pipe', 'w'],
                2 => ['pipe', 'w']
            ];
            $process = proc_open(['python3', $updateScript], $descriptorSpec, $pipes);
            if (!is_resource($process)) {
                $this->logger->error("Konnte python3-Prozess nicht starten");
                return false;
            }
            fclose($pipes[0]);
            $stdout = stream_get_contents($pipes[1]);
            fclose($pipes[1]);
            $stderr = stream_get_contents($pipes[2]);
            fclose($pipes[2]);
            $exitCode = proc_close($process);
            if ($exitCode === 0) {
                $this->logger->info("docs.db aktualisiert");
                return true;
            } else {
                $this->logger->error("DB-Update fehlgeschlagen: " . trim($stderr));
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
            $treeScript = WORKSPACE . '/scripts/tree_indexer_v2.py';
            if (!file_exists($treeScript)) {
                $this->logger->warn("tree_indexer_v2.py nicht gefunden: {$treeScript}");
                return false;
            }
            $descriptorSpec = [
                0 => ['pipe', 'r'],
                1 => ['pipe', 'w'],
                2 => ['pipe', 'w']
            ];
            $process = proc_open(['python3', $treeScript], $descriptorSpec, $pipes);
            if (!is_resource($process)) {
                $this->logger->error("Konnte python3-Prozess nicht starten");
                return false;
            }
            fclose($pipes[0]);
            $stdout = stream_get_contents($pipes[1]);
            fclose($pipes[1]);
            $stderr = stream_get_contents($pipes[2]);
            fclose($pipes[2]);
            $exitCode = proc_close($process);
            if ($exitCode === 0) {
                $this->logger->info("tree.db v2 aktualisiert");
                return true;
            } else {
                $this->logger->error("Tree-DB v2 fehlgeschlagen: " . trim($stderr));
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
            $pattern = BACKUP_DIR . '/*_' . $dbName . '.bak';
            $backups = glob($pattern);
            if ($backups === false) {
                continue;
            }
            foreach ($backups as $backup) {
                try {
                    $basename = basename($backup);
                    $parts = explode('_', $basename);
                    if (count($parts) < 2) {
                        $this->logger->warn("Konnte Backup-Datum nicht parsen: {$basename}");
                        continue;
                    }
                    $dateStr = $parts[0];
                    $timeStr = $parts[1];
                    $backupTime = DateTime::createFromFormat('Y-m-d_H-i', $dateStr . '_' . substr($timeStr, 0, 2) . '-' . substr($timeStr, 2, 2));
                    if (!$backupTime) {
                        $this->logger->warn("Konnte Backup-Datum nicht parsen: {$basename}");
                        continue;
                    }
                    if ($backupTime < $cutoff) {
                        unlink($backup);
                        $deleted++;
                        $this->logger->info("Altes Backup geloescht: {$basename}");
                    }
                } catch (Exception $e) {
                    $this->logger->warn("Konnte Backup-Datum nicht parsen: " . basename($backup));
                }
            }
        }
        if ($deleted === 0) {
            $this->logger->info("Keine alten Backups zum Loeschen");
        } else {
            $this->logger->info("{$deleted} alte Backups geloescht (< 3 Tage)");
        }
    }

    public function runCycle(): void
    {
        $this->logger->info(str_repeat('=', 60));
        $this->logger->info("DB MAINTAINER CYCLE START");
        $this->logger->info(str_repeat('=', 60));

        $state = $this->loadState();

        // 1. Tree
        $this->logger->info("Fuehre tree/find aus...");
        $treeOutput = $this->runTreeCommand();
        if ($treeOutput !== null) {
            $this->updateTreeFile($treeOutput);
            $state['last_tree_update'] = (new DateTime())->format(DateTime::ATOM);
        }

        // 2. tree.db
        $this->logger->info("Aktualisiere tree.db v2...");
        $this->updateTreeDbV2();

        // 3. Changes
        $this->logger->info("Pruefe auf Dokumentations-Aenderungen...");
        [$changes, $currentHashes] = $this->checkForChanges();
        if (!empty($changes)) {
            $this->logger->info(count($changes) . " Aenderungen gefunden:");
            $count = min(10, count($changes));
            for ($i = 0; $i < $count; $i++) {
                $this->logger->info("  - " . $changes[$i]);
            }
            if (count($changes) > 10) {
                $this->logger->info("  ... und " . (count($changes) - 10) . " weitere");
            }
            $this->logger->info("Aktualisiere docs.db...");
            if ($this->updateDatabases()) {
                $state['last_check'] = (new DateTime())->format(DateTime::ATOM);
                $state['file_hashes'] = $currentHashes;
            }
        } else {
            $this->logger->info("Keine Dokumentations-Aenderungen gefunden");
        }

        // 4. Backup
        $lastBackup = $state['last_backup'] ?? null;
        $doBackup = true;
        if ($lastBackup !== null) {
            try {
                $lastBackupTime = new DateTimeImmutable($lastBackup);
                $now = new DateTimeImmutable();
                $interval = $now->diff($lastBackupTime);
                $hours = $interval->h + ($interval->days * 24);
                $doBackup = $hours >= 1;
            } catch (Exception $e) {
                $doBackup = true;
            }
        }

        if ($doBackup) {
            $this->logger->info("Erstelle stuendliches Backup...");
            $this->createBackup();
            $state['last_backup'] = (new DateTime())->format(DateTime::ATOM);
            $this->logger->info("Raeume alte Backups auf (3 Tage Retention)...");
            $this->cleanupOldBackups();
        } else {
            $this->logger->info("Backup nicht noetig (letztes < 1h)");
        }

        $this->saveState($state);

        $this->logger->info(str_repeat('=', 60));
        $this->logger->info("DB MAINTAINER CYCLE END");
        $this->logger->info(str_repeat('=', 60));
    }
}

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
