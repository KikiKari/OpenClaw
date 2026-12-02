<?php
// abstraction-provenance: {"artifact_sha256": "429ea1a5196a92522217519f2ea2dc721edf47999a1bd88d920fcbc4fceaac3b", "source_sha256": "5b380d1a67da5f2652bc4d722b5a632cc7d287de264a2e8af36a525e00d5a9ec", "target_language": "php"}
// db_maintainer_adapted.py — portiert nach php
// Quelle: python, OpenClaw@gateway2:db_maintainer_adapted.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
/**
 * Database Maintainer Sub-Agent - Adapted for container
 * Automated database maintenance with 30min checks, hourly backups (3 days retention),
 * band tree command execution for important/openclaw-tree.txt
 */

// Use the actual workspace path inside container
define('WORKSPACE', '/workspace/.openclaw/workspace');
define('DB_DIR', WORKSPACE . '/db');
define('BACKUP_DIR', DB_DIR . '/backups');
define('LOG_DIR', WORKSPACE . '/logs/db-maintainer');
define('IMPORTANT_DIR', WORKSPACE . '/important');

// Verzeichnisse erstellen
@mkdir(BACKUP_DIR, 0755, true);
@mkdir(LOG_DIR, 0755, true);

class Logger {
    private $logFile;
    
    /** Einfacher Logger mit Datei-Ausgabe */
    public function __construct() {
        $today = date('Y-m-d');
        $this->logFile = LOG_DIR . "/{$today}.log";
    }
    
    public function log($level, $message) {
        $timestamp = date('Y-m-d H:i:s');
        $line = "[{$timestamp}] [{$level}] {$message}\n";
        echo $line;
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
        $this->stateFile = DB_DIR . "/maintainer_state.json";
    }
    
    /** Lädt letzten Check-Zustand */
    public function loadState() {
        if (file_exists($this->stateFile)) {
            $content = file_get_contents($this->stateFile);
            return json_decode($content, true) ?: [
                'last_check' => null,
                'last_backup' => null,
                'last_tree_update' => null,
                'file_hashes' => []
            ];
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
        if (!file_exists($filepath)) {
            return null;
        }
        return md5_file($filepath);
    }
    
    /** Führt tree -a -L 6 auf workspace aus und gibt Ergebnis zurück */
    public function runTreeCommand() {
        try {
            // First try to use system tree command
            $descriptorspec = [
                0 => ["pipe", "r"],
                1 => ["pipe", "w"],
                2 => ["pipe", "w"]
            ];
            
            $process = proc_open(['tree', '-a', '-L', '6', WORKSPACE], $descriptorspec, $pipes);
            
            if (is_resource($process)) {
                fclose($pipes[0]);
                $output = stream_get_contents($pipes[1]);
                $error = stream_get_contents($pipes[2]);
                fclose($pipes[1]);
                fclose($pipes[2]);
                $return_value = proc_close($process);
                
                if ($return_value === 0) {
                    $this->logger->info("tree -a -L 6 erfolgreich ausgeführt");
                    return $output;
                } else {
                    $this->logger->warn("tree command fehlgeschlagen: {$error}, fallback to PHP implementation");
                    return $this->phpTree();
                }
            } else {
                $this->logger->warn("tree command nicht gefunden, verwende PHP Implementation");
                return $this->phpTree();
            }
        } catch (Exception $e) {
            $this->logger->error("tree command Exception: " . $e->getMessage());
            return $this->phpTree();
        }
    }
    
    /** PHP implementation of tree -a -L 6 */
    private function phpTree() {
        try {
            $lines = [];
            $maxDepth = 6;
            
            $lines[] = basename(WORKSPACE);
            $this->walkDirectory(WORKSPACE, $lines, "", 0, $maxDepth);
            
            return implode("\n", $lines);
        } catch (Exception $e) {
            $this->logger->error("PHP tree implementation failed: " . $e->getMessage());
            return "Error generating tree: " . $e->getMessage();
        }
    }
    
    private function walkDirectory($dirPath, &$lines, $prefix, $depth, $maxDepth) {
        if ($depth > $maxDepth) {
            return;
        }
        
        try {
            $entries = scandir($dirPath);
            if ($entries === false) {
                throw new Exception("Cannot read directory");
            }
            
            // Filter out . and .. directories
            $entries = array_filter($entries, function($entry) {
                return $entry !== '.' && $entry !== '..';
            });
            
            // Sort entries case-insensitive
            usort($entries, function($a, $b) {
                return strcasecmp($a, $b);
            });
            
            $entryCount = count($entries);
            for ($i = 0; $i < $entryCount; $i++) {
                $entry = $entries[$i];
                $isLast = ($i === $entryCount - 1);
                $connector = $isLast ? "└── " : "├── ";
                $lines[] = $prefix . $connector . $entry;
                
                $fullPath = $dirPath . DIRECTORY_SEPARATOR . $entry;
                if (is_dir($fullPath) && $depth < $maxDepth) {
                    $extension = $isLast ? "    " : "│   ";
                    $this->walkDirectory($fullPath, $lines, $prefix . $extension, $depth + 1, $maxDepth);
                }
            }
        } catch (Exception $e) {
            $lines[] = $prefix . "└── [Permission Denied]";
        }
    }
    
    /** Schreibt tree-output in important/openclaw-tree.txt */
    public function updateTreeFile($treeOutput) {
        if (!$treeOutput) {
            return false;
        }
        
        $treeFile = IMPORTANT_DIR . "/openclaw-tree.txt";
        
        // Header mit Timestamp
        $header = "# OpenClaw Workspace Tree\n" .
                  "# Generiert: " . date('c') . "\n" .
                  "# Befehl: tree -a -L 6 " . WORKSPACE . "\n" .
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
        $workspaceLen = strlen(WORKSPACE);
        
        // Find all .md files recursively
        $iterator = new RecursiveIteratorIterator(
            new RecursiveDirectoryIterator(WORKSPACE, RecursiveDirectoryIterator::SKIP_DOTS)
        );
        
        foreach ($iterator as $file) {
            if ($file->isFile() && !$file->isLink() && strtolower($file->getExtension()) === 'md') {
                $relativePath = substr($file->getPathname(), $workspaceLen + 1);
                
                // Skip backups and node_modules
                if (strpos($relativePath, 'db/backups') === false && 
                    strpos($relativePath, 'node_modules') === false) {
                    
                    $docs[] = [
                        'path' => $relativePath,
                        'hash' => $this->getFileHash($file->getPathname()),
                        'mtime' => $file->getMTime()
                    ];
                }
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
        foreach ($state['file_hashes'] as $oldPath => $oldHash) {
            if (!isset($currentHashes[$oldPath])) {
                $changes[] = "DELETED: {$oldPath}";
            }
        }
        
        return [$changes, $currentHashes];
    }
    
    /** Führt DB-Update-Scripts aus */
    public function updateDatabases() {
        try {
            // Update docs.db
            $scriptPath = WORKSPACE . '/scripts/update_docs_db.py';
            if (!file_exists($scriptPath)) {
                $this->logger->error("Script not found: {$scriptPath}");
                return false;
            }
            
            $descriptorspec = [
                0 => ["pipe", "r"],
                1 => ["pipe", "w"],
                2 => ["pipe", "w"]
            ];
            
            $process = proc_open(['python3', $scriptPath], $descriptorspec, $pipes);
            
            if (is_resource($process)) {
                fclose($pipes[0]);
                $output = stream_get_contents($pipes[1]);
                $error = stream_get_contents($pipes[2]);
                fclose($pipes[1]);
                fclose($pipes[2]);
                $return_value = proc_close($process);
                
                if ($return_value === 0) {
                    $this->logger->info("docs.db aktualisiert");
                    return true;
                } else {
                    $this->logger->error("DB-Update fehlgeschlagen: {$error}");
                    return false;
                }
            } else {
                $this->logger->error("Failed to start process");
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
            $scriptPath = WORKSPACE . '/scripts/tree_indexer_v2.py';
            if (!file_exists($scriptPath)) {
                $this->logger->error("Script not found: {$scriptPath}");
                return false;
            }
            
            $descriptorspec = [
                0 => ["pipe", "r"],
                1 => ["pipe", "w"],
                2 => ["pipe", "w"]
            ];
            
            $process = proc_open(['python3', $scriptPath], $descriptorspec, $pipes);
            
            if (is_resource($process)) {
                fclose($pipes[0]);
                $output = stream_get_contents($pipes[1]);
                $error = stream_get_contents($pipes[2]);
                fclose($pipes[1]);
                fclose($pipes[2]);
                $return_value = proc_close($process);
                
                if ($return_value === 0) {
                    $this->logger->info("tree.db v2 aktualisiert");
                    return true;
                } else {
                    $this->logger->error("Tree-DB v2 fehlgeschlagen: {$error}");
                    return false;
                }
            } else {
                $this->logger->error("Failed to start process");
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
            $source = DB_DIR . "/{$dbName}";
            if (file_exists($source)) {
                $backupName = "{$timestamp}_{$dbName}.bak";
                $backupPath = BACKUP_DIR . "/{$backupName}";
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
            $pattern = BACKUP_DIR . "/*_{$dbName}.bak";
            $backups = glob($pattern);
            
            foreach ($backups as $backup) {
                // Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
                try {
                    $filename = basename($backup);
                    $parts = explode('_', $filename);
                    if (count($parts) >= 2) {
                        $dateStr = $parts[0];
                        $timeStr = $parts[1];
                        $backupTime = DateTime::createFromFormat('Y-m-d_H-i', "{$dateStr}_{$timeStr}");
                        
                        if ($backupTime && $backupTime < $cutoff) {
                            unlink($backup);
                            $deleted++;
                            $this->logger->info("Altes Backup gelöscht: " . basename($backup));
                        }
                    }
                } catch (Exception $e) {
                    $this->logger->warn("Konnte Backup-Datum nicht parsen: " . basename($backup));
                }
            }
        }
        
        if ($deleted === 0) {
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
        
        if (!empty($changes)) {
            $this->logger->info(count($changes) . " Änderungen gefunden:");
            $displayCount = min(10, count($changes));
            for ($i = 0; $i < $displayCount; $i++) {
                $this->logger->info("  - {$changes[$i]}");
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
        if ($lastBackup) {
            $lastBackupTime = new DateTime($lastBackup);
            $now = new DateTime();
            $interval = $now->diff($lastBackupTime);
            $hoursDiff = $interval->h + ($interval->days * 24);
            $doBackup = $hoursDiff >= 1;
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
