<?php
// abstraction-provenance: {"artifact_sha256": "b26c4ee1b234a0871fe1b1ac56ecca3d315d9dec033d56d028baa5ef9acdb0ed", "source_sha256": "f7cd9fc1fe6b9909bb0df672b2313709a085b2793c5d761844bc91cea2053c8c", "target_language": "php"}
// db_maintainer.py — portiert nach php
// Quelle: python, OpenClaw@gateway2:db_maintainer.py
// auch in: OpenClaw@gateway2:db_maintainer_custom.py
// auch in: OpenClaw@gateway2:db-maintainer.py
// auch in: OpenClaw@gateway2:tmp/db_maintainer.py
// auch in: 2 weiteren Fundstellen
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
/**
 * Database Maintainer Sub-Agent
 * Automated database maintenance with 30min checks, hourly backups (3 days retention),
 * band tree command execution for important/openclaw-tree.txt
 */

$WORKSPACE = "/workspace";
$DB_DIR = $WORKSPACE . "/db";
$BACKUP_DIR = $DB_DIR . "/backups";
$LOG_DIR = $WORKSPACE . "/logs/db-maintainer";
$IMPORTANT_DIR = $WORKSPACE . "/important";

// Verzeichnisse erstellen
@mkdir($BACKUP_DIR, 0755, true);
@mkdir($LOG_DIR, 0755, true);

class Logger {
    private $logFile;
    
    /** Einfacher Logger mit Datei-Ausgabe */
    public function __construct() {
        $today = date('Y-m-d');
        $this->logFile = $GLOBALS['LOG_DIR'] . "/" . $today . ".log";
    }
    
    public function log($level, $message) {
        $timestamp = date('Y-m-d H:i:s');
        $line = "[{$timestamp}] [{$level}] {$message}\n";
        echo trim($line) . "\n";
        file_put_contents($this->logFile, $line, FILE_APPEND | LOCK_EX);
    }
    
    public function info($msg) { $this->log('INFO', $msg); }
    public function warn($msg) { $this->log('WARN', $msg); }
    public function error($msg) { $this->log('ERROR', $msg); }
}

class DatabaseMaintainer {
    private $logger;
    private $stateFile;
    private $retentionDays = 3; // 3 Tage Backup-Aufbewahrung
    
    public function __construct() {
        $this->logger = new Logger();
        $this->stateFile = $GLOBALS['DB_DIR'] . "/maintainer_state.json";
    }
    
    /** Lädt letzten Check-Zustand */
    public function loadState() {
        if (file_exists($this->stateFile)) {
            $content = file_get_contents($this->stateFile);
            return json_decode($content, true);
        }
        return [
            'last_check' => null,
            'last_backup' => null,
            'last_tree_update' => null,
            'file_hashes' => []
        ];
    }
    
    /** Speichert aktuellen Zustand */
    public function saveState($state) {
        file_put_contents($this->stateFile, json_encode($state, JSON_PRETTY_PRINT));
    }
    
    /** Berechnet MD5-Hash einer Datei */
    public function getFileHash($filepath) {
        if (!file_exists($filepath)) return null;
        return md5_file($filepath);
    }
    
    /** Führt tree -a -L 6 auf workspace aus und gibt Ergebnis zurück */
    public function runTreeCommand() {
        try {
            $command = "tree -a -L 6 " . escapeshellarg($GLOBALS['WORKSPACE']);
            $output = shell_exec($command . " 2>&1");
            $returnCode = 0;
            
            // Prüfe ob der Befehl erfolgreich war
            if (strpos($output, "command not found") !== false || 
                strpos($output, "not recognized") !== false) {
                $returnCode = 1;
            }
            
            if ($returnCode === 0) {
                $this->logger->info("tree -a -L 6 erfolgreich ausgeführt");
                return $output;
            } else {
                $this->logger->error("tree command fehlgeschlagen: " . $output);
                return null;
            }
        } catch (Exception $e) {
            $this->logger->error("tree command Exception: " . $e->getMessage());
            return null;
        }
    }
    
    /** Schreibt tree-output in important/openclaw-tree.txt */
    public function updateTreeFile($treeOutput) {
        if (!$treeOutput) {
            return false;
        }
        
        $treeFile = $GLOBALS['IMPORTANT_DIR'] . "/openclaw-tree.txt";
        
        // Header mit Timestamp
        $header = "# OpenClaw Workspace Tree\n" .
                  "# Generiert: " . date('c') . "\n" .
                  "# Befehl: tree -a -L 6 " . $GLOBALS['WORKSPACE'] . "\n" .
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
    
    /** Scannt alle .md Dateien auf Änderungen */
    public function scanDocumentations() {
        $docs = [];
        $workspaceLen = strlen($GLOBALS['WORKSPACE']) + 1;
        
        // Finde alle .md Dateien rekursiv
        $iterator = new RecursiveIteratorIterator(
            new RecursiveDirectoryIterator($GLOBALS['WORKSPACE'], RecursiveDirectoryIterator::SKIP_DOTS)
        );
        
        foreach ($iterator as $file) {
            if ($file->getExtension() === 'md' && 
                strpos($file->getPathname(), '/db/backups/') === false &&
                strpos($file->getPathname(), '/node_modules/') === false) {
                
                $relativePath = substr($file->getPathname(), $workspaceLen);
                $docs[] = [
                    'path' => $relativePath,
                    'hash' => $this->getFileHash($file->getPathname()),
                    'mtime' => $file->getMTime()
                ];
            }
        }
        
        return $docs;
    }
    
    /** Prüft auf Änderungen seit letztem Lauf */
    public function checkForChanges() {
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
        foreach (array_keys($state['file_hashes']) as $oldPath) {
            if (!isset($currentHashes[$oldPath])) {
                $changes[] = "DELETED: {$oldPath}";
            }
        }
        
        return [$changes, $currentHashes];
    }
    
    /** Führt DB-Update-Scripts aus */
    public function updateDatabases() {
        try {
            $script = $GLOBALS['WORKSPACE'] . '/scripts/update_docs_db.py';
            if (!file_exists($script)) {
                $this->logger->error("Update script nicht gefunden: " . $script);
                return false;
            }
            
            $command = "python3 " . escapeshellarg($script);
            $output = shell_exec($command . " 2>&1");
            
            if (strpos($output, "Error") === false && strpos($output, "Exception") === false) {
                $this->logger->info("docs.db aktualisiert");
                return true;
            } else {
                $this->logger->error("DB-Update fehlgeschlagen: " . $output);
                return false;
            }
        } catch (Exception $e) {
            $this->logger->error("DB-Update Exception: " . $e->getMessage());
            return false;
        }
    }
    
    /** Führt tree_indexer_v2.py aus */
    public function updateTreeDbV2() {
        try {
            $script = $GLOBALS['WORKSPACE'] . '/scripts/tree_indexer_v2.py';
            if (!file_exists($script)) {
                $this->logger->error("Tree indexer script nicht gefunden: " . $script);
                return false;
            }
            
            $command = "python3 " . escapeshellarg($script);
            $output = shell_exec($command . " 2>&1");
            
            if (strpos($output, "Error") === false && strpos($output, "Exception") === false) {
                $this->logger->info("tree.db v2 aktualisiert");
                return true;
            } else {
                $this->logger->error("Tree-DB v2 fehlgeschlagen: " . $output);
                return false;
            }
        } catch (Exception $e) {
            $this->logger->error("Tree-DB v2 Exception: " . $e->getMessage());
            return false;
        }
    }
    
    /** Erstellt Backup beider Datenbanken */
    public function createBackup() {
        $timestamp = date('Y-m-d_H-i');
        
        foreach (['docs.db', 'tree.db'] as $dbName) {
            $source = $GLOBALS['DB_DIR'] . "/" . $dbName;
            if (file_exists($source)) {
                $backupName = "{$timestamp}_{$dbName}.bak";
                $backupPath = $GLOBALS['BACKUP_DIR'] . "/" . $backupName;
                if (copy($source, $backupPath)) {
                    $this->logger->info("Backup erstellt: {$backupName}");
                }
            }
        }
        
        return $timestamp;
    }
    
    /** Löscht Backups älter als 3 Tage */
    public function cleanupOldBackups() {
        $cutoff = new DateTime("-{$this->retentionDays} days");
        $deleted = 0;
        
        foreach (['docs.db', 'tree.db'] as $dbName) {
            $pattern = $GLOBALS['BACKUP_DIR'] . "/*_{$dbName}.bak";
            $backups = glob($pattern);
            
            foreach ($backups as $backup) {
                // Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
                $filename = basename($backup);
                $parts = explode('_', $filename);
                if (count($parts) >= 3) {
                    try {
                        $dateStr = $parts[0];
                        $timeStr = $parts[1];
                        $backupTime = DateTime::createFromFormat('Y-m-d_H-i', "{$dateStr}_{$timeStr}");
                        
                        if ($backupTime && $backupTime < $cutoff) {
                            unlink($backup);
                            $deleted++;
                            $this->logger->info("Altes Backup gelöscht: " . $filename);
                        }
                    } catch (Exception $e) {
                        $this->logger->warn("Konnte Backup-Datum nicht parsen: " . $filename);
                    }
                }
            }
        }
        
        if ($deleted == 0) {
            $this->logger->info("Keine alten Backups zum Löschen");
        } else {
            $this->logger->info("{$deleted} alte Backups gelöscht (< 3 Tage)");
        }
    }
    
    /** Ein kompletter Wartungszyklus */
    public function runCycle() {
        $this->logger->info(str_repeat("=", 60));
        $this->logger->info("DB MAINTAINER CYCLE START");
        $this->logger->info(str_repeat("=", 60));
        
        $state = $this->loadState();
        
        // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        $this->logger->info("Führe tree -a -L 8 aus...");
        $treeOutput = $this->runTreeCommand();
        if ($treeOutput) {
            $this->updateTreeFile($treeOutput);
            $state['last_tree_update'] = date('c');
        }
        
        // 2. tree.db aktualisieren (intern v2)
        $this->logger->info("Aktualisiere tree.db v2...");
        $this->updateTreeDbV2();
        
        // 3. Änderungen prüfen
        $this->logger->info("Prüfe auf Dokumentations-Änderungen...");
        list($changes, $currentHashes) = $this->checkForChanges();
        
        if (count($changes) > 0) {
            $this->logger->info(count($changes) . " Änderungen gefunden:");
            $displayCount = min(10, count($changes));
            for ($i = 0; $i < $displayCount; $i++) {
                $this->logger->info("  - " . $changes[$i]);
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
        
        $doBackup = false;
        if ($lastBackup) {
            $lastBackupTime = new DateTime($lastBackup);
            $now = new DateTime();
            $interval = $now->diff($lastBackupTime);
            $hoursDiff = $interval->h + ($interval->days * 24);
            $doBackup = $hoursDiff >= 1;
        } else {
            $doBackup = true;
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
        
        $this->logger->info(str_repeat("=", 60));
        $this->logger->info("DB MAINTAINER CYCLE END");
        $this->logger->info(str_repeat("=", 60));
    }
}

/** Hauptfunktion */
function main() {
    $maintainer = new DatabaseMaintainer();
    
    try {
        $maintainer->runCycle();
    } catch (Exception $e) {
        $maintainer->logger->error("CRITICAL ERROR: " . $e->getMessage());
        exit(1);
    }
}

main();
