<?php
// abstraction-provenance: {"artifact_sha256": "bd42faefa3e06da16b05f4bdd70094006597b1a17b93e2f764605534d336f30a", "source_sha256": "28dc4d8a4fae9b52f4c819847295d39a8cb5619addbeacc425d2c9f4a32fa1c9", "target_language": "php"}
// db_maintainer_modified.py — portiert nach php
// Quelle: python, OpenClaw@gateway2:db_maintainer_modified.py
// auch in: OpenClaw@gateway2:db_maintainer_fixed.py
// auch in: OpenClaw@gateway2:skills/db-maintainer/scripts/db_maintainer.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py
/**
 * Database Maintainer Sub-Agent
 * Automated database maintenance with 30min checks, hourly backups (3 days retention),
 * band tree command execution for important/openclaw-tree.txt
 */

define('WORKSPACE', '/home/openclaw/.openclaw/workspace');
define('DB_DIR', WORKSPACE . '/db');
define('BACKUP_DIR', DB_DIR . '/backups');
define('LOG_DIR', WORKSPACE . '/logs/db-maintainer');
define('IMPORTANT_DIR', WORKSPACE . '/important');

// Verzeichnisse erstellen
@mkdir(BACKUP_DIR, 0755, true);
@mkdir(LOG_DIR, 0755, true);
@mkdir(IMPORTANT_DIR, 0755, true);

class Logger
{
    private $logFile;

    public function __construct()
    {
        $today = date('Y-m-d');
        $this->logFile = LOG_DIR . '/' . $today . '.log';
    }

    private function logLine($level, $message)
    {
        $timestamp = date('Y-m-d H:i:s');
        $line = "[{$timestamp}] [{$level}] {$message}";
        echo $line . PHP_EOL;
        $content = $line . PHP_EOL;
        file_put_contents($this->logFile, $content, FILE_APPEND | LOCK_EX);
    }

    public function info($msg) { $this->logLine('INFO', $msg); }
    public function warn($msg) { $this->logLine('WARN', $msg); }
    public function error($msg) { $this->logLine('ERROR', $msg); }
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

    private function loadState()
    {
        if (file_exists($this->stateFile)) {
            $content = file_get_contents($this->stateFile);
            $state = json_decode($content, true);
            if ($state === null) {
                $state = [
                    'last_check' => null,
                    'last_backup' => null,
                    'last_tree_update' => null,
                    'file_hashes' => []
                ];
            }
            return $state;
        }
        return [
            'last_check' => null,
            'last_backup' => null,
            'last_tree_update' => null,
            'file_hashes' => []
        ];
    }

    private function saveState($state)
    {
        $json = json_encode($state, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES);
        file_put_contents($this->stateFile, $json, LOCK_EX);
    }

    private function getFileHash($filepath)
    {
        try {
            if (!file_exists($filepath) || !is_readable($filepath)) {
                return null;
            }
            return md5_file($filepath);
        } catch (Exception $e) {
            return null;
        }
    }

    private function runTreeCommand()
    {
        try {
            $workspaceEscaped = escapeshellarg(WORKSPACE);
            $command = "tree -a -L 6 {$workspaceEscaped} 2>&1";
            $output = [];
            $returnCode = 0;
            exec($command, $output, $returnCode);
            $stdout = implode(PHP_EOL, $output);

            if ($returnCode === 0) {
                $this->logger->info("tree -a -L 6 erfolgreich ausgeführt");
                return $stdout;
            } else {
                $this->logger->error("tree command fehlgeschlagen: " . $stdout);
                return null;
            }
        } catch (Exception $e) {
            $this->logger->error("tree command Exception: " . $e->getMessage());
            return null;
        }
    }

    private function updateTreeFile($treeOutput)
    {
        if (!$treeOutput) {
            return false;
        }

        $treeFile = IMPORTANT_DIR . '/openclaw-tree.txt';

        $header = "# OpenClaw Workspace Tree\n" .
                  "# Generiert: " . date('c') . "\n" .
                  "# Befehl: tree -a -L 6 " . WORKSPACE . "\n" .
                  "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";

        try {
            file_put_contents($treeFile, $header . $treeOutput, LOCK_EX);
            $this->logger->info("openclaw-tree.txt aktualisiert: " . $treeFile);
            return true;
        } catch (Exception $e) {
            $this->logger->error("Fehler beim Schreiben von openclaw-tree.txt: " . $e->getMessage());
            return false;
        }
    }

    private function scanDocumentations()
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

                $relativePath = str_replace(WORKSPACE . '/', '', $mdFile);
                if (strpos($relativePath, 'db/backups') !== false || strpos($relativePath, 'node_modules') !== false) {
                    continue;
                }

                $hash = $this->getFileHash($mdFile);
                $mtime = filemtime($mdFile);

                $docs[] = [
                    'path' => $relativePath,
                    'hash' => $hash,
                    'mtime' => $mtime
                ];
            }
        }

        return $docs;
    }

    private function checkForChanges()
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
        foreach ($state['file_hashes'] as $oldPath => $oldHash) {
            if (!isset($currentHashes[$oldPath])) {
                $changes[] = "DELETED: {$oldPath}";
            }
        }

        return [$changes, $currentHashes];
    }

    private function updateDatabases()
    {
        try {
            $scriptPath = WORKSPACE . '/scripts/update_docs_db.py';
            $scriptEscaped = escapeshellarg($scriptPath);
            $command = "python3 {$scriptEscaped} 2>&1";
            $output = [];
            $returnCode = 0;
            exec($command, $output, $returnCode);
            $stdout = implode(PHP_EOL, $output);

            if ($returnCode === 0) {
                $this->logger->info("docs.db aktualisiert");
                return true;
            } else {
                $this->logger->error("DB-Update fehlgeschlagen: " . $stdout);
                return false;
            }
        } catch (Exception $e) {
            $this->logger->error("DB-Update Exception: " . $e->getMessage());
            return false;
        }
    }

    private function updateTreeDbV2()
    {
        try {
            $scriptPath = WORKSPACE . '/scripts/tree_indexer_v2.py';
            $scriptEscaped = escapeshellarg($scriptPath);
            $command = "python3 {$scriptEscaped} 2>&1";
            $output = [];
            $returnCode = 0;
            exec($command, $output, $returnCode);
            $stdout = implode(PHP_EOL, $output);

            if ($returnCode === 0) {
                $this->logger->info("tree.db v2 aktualisiert");
                return true;
            } else {
                $this->logger->error("Tree-DB v2 fehlgeschlagen: " . $stdout);
                return false;
            }
        } catch (Exception $e) {
            $this->logger->error("Tree-DB v2 Exception: " . $e->getMessage());
            return false;
        }
    }

    private function createBackup()
    {
        $timestamp = date('Y-m-d_H-i');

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

    private function cleanupOldBackups()
    {
        $cutoff = time() - ($this->retentionDays * 24 * 60 * 60);
        $deleted = 0;

        foreach (['docs.db', 'tree.db'] as $dbName) {
            $globPattern = BACKUP_DIR . '/*_' . $dbName . '.bak';
            $backups = glob($globPattern);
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

                $dateStr = $parts[0];
                $timeStr = $parts[1];
                $datePart = str_replace('.bak', '', $timeStr);
                $backupTimeStr = $dateStr . '_' . $datePart;

                try {
                    $backupTime = DateTime::createFromFormat('Y-m-d_H-i', $backupTimeStr);
                    if ($backupTime === false) {
                        $this->logger->warn("Konnte Backup-Datum nicht parsen: {$basename}");
                        continue;
                    }

                    if ($backupTime->getTimestamp() < $cutoff) {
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

    public function runCycle()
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
            $state['last_tree_update'] = date('c');
        }

        // 2. tree.db aktualisieren (intern v2)
        $this->logger->info("Aktualisiere tree.db v2...");
        $this->updateTreeDbV2();

        // 3. Änderungen prüfen
        $this->logger->info("Prüfe auf Dokumentations-Änderungen...");
        [$changes, $currentHashes] = $this->checkForChanges();

        if (!empty($changes)) {
            $this->logger->info(count($changes) . " Änderungen gefunden:");
            $count = 0;
            foreach ($changes as $change) {
                if ($count >= 10) {
                    break;
                }
                $this->logger->info("  - {$change}");
                $count++;
            }
            if (count($changes) > 10) {
                $this->logger->info("  ... und " . (count($changes) - 10) . " weitere");
            }

            // 4. docs.db aktualisieren
            $this->logger->info("Aktualisiere docs.db...");
            if ($this->updateDatabases()) {
                $state['last_check'] = date('c');
                $state['file_hashes'] = $currentHashes;
            }
        } else {
            $this->logger->info("Keine Dokumentations-Änderungen gefunden");
        }

        // 5. Prüfe ob Backup fällig (stündlich)
        $lastBackup = $state['last_backup'] ?? null;

        $doBackup = true;
        if ($lastBackup !== null) {
            $lastBackupTime = DateTime::createFromFormat('c', $lastBackup);
            if ($lastBackupTime !== false) {
                $now = new DateTime();
                $interval = $now->diff($lastBackupTime);
                $hours = $interval->h + ($interval->d * 24);
                if ($hours < 1) {
                    $doBackup = false;
                }
            }
        }

        if ($doBackup) {
            $this->logger->info("Erstelle stündliches Backup...");
            $timestamp = $this->createBackup();
            $state['last_backup'] = date('c');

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

function main()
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
