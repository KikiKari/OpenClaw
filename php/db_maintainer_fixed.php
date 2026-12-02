<?php
// abstraction-provenance: {"artifact_sha256": "a248899b6f15511226e4e5210670149b61702b9ad20efa1b4c6406f968e73b28", "source_sha256": "099880ca3659e8eed309414d8fe92794760659c816c830a403caac4d126b7766", "target_language": "php"}
// db_maintainer_fixed.py — portiert nach php
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_fixed.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py
/**
 * Database Maintainer Sub-Agent
 * Automated database maintenance with 30min checks, hourly backups (3 days retention),
 * band tree command execution for important/openclaw-tree.txt
 */

define('WORKSPACE', '/workspace');
define('DB_DIR', WORKSPACE . '/db');
define('BACKUP_DIR', DB_DIR . '/backups');
define('LOG_DIR', WORKSPACE . '/logs/db-maintainer');
define('IMPORTANT_DIR', WORKSPACE . '/important');

// Verzeichnisse erstellen
@mkdir(BACKUP_DIR, 0755, true);
@mkdir(LOG_DIR, 0755, true);

class Logger {
    private $log_file;
    
    public function __construct() {
        $today = date('Y-m-d');
        $this->log_file = LOG_DIR . '/' . $today . '.log';
    }
    
    private function log($level, $message) {
        $timestamp = date('Y-m-d H:i:s');
        $line = "[$timestamp] [$level] $message";
        echo $line . PHP_EOL;
        $file = fopen($this->log_file, 'a');
        if ($file) {
            fwrite($file, $line . PHP_EOL);
            fclose($file);
        }
    }
    
    public function info($msg) { $this->log('INFO', $msg); }
    public function warn($msg) { $this->log('WARN', $msg); }
    public function error($msg) { $this->log('ERROR', $msg); }
}

class DatabaseMaintainer {
    private $logger;
    private $state_file;
    private $retention_days = 3;
    
    public function __construct() {
        $this->logger = new Logger();
        $this->state_file = DB_DIR . '/maintainer_state.json';
    }
    
    private function loadState() {
        if (file_exists($this->state_file)) {
            $content = file_get_contents($this->state_file);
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
    
    private function saveState($state) {
        $json = json_encode($state, JSON_PRETTY_PRINT);
        file_put_contents($this->state_file, $json);
    }
    
    private function getFileHash($filepath) {
        try {
            if (file_exists($filepath) && is_readable($filepath)) {
                return md5_file($filepath);
            }
        } catch (Exception $e) {
            // ignore
        }
        return null;
    }
    
    private function runTreeCommand() {
        try {
            $workspace = WORKSPACE;
            $cmd = "tree -a -L 6 " . escapeshellarg($workspace);
            $descriptorspec = [
                0 => ['pipe', 'r'],
                1 => ['pipe', 'w'],
                2 => ['pipe', 'w']
            ];
            $process = proc_open($cmd, $descriptorspec, $pipes);
            
            if (is_resource($process)) {
                fclose($pipes[0]);
                $stdout = stream_get_contents($pipes[1]);
                fclose($pipes[1]);
                $stderr = stream_get_contents($pipes[2]);
                fclose($pipes[2]);
                $returncode = proc_close($process);
                
                if ($returncode === 0) {
                    $this->logger->info("tree -a -L 6 erfolgreich ausgeführt");
                    return $stdout;
                } else {
                    $this->logger->error("tree command fehlgeschlagen: " . trim($stderr));
                    return null;
                }
            } else {
                $this->logger->error("Konnte tree-Prozess nicht starten");
                return null;
            }
        } catch (Exception $e) {
            $this->logger->error("tree command Exception: " . $e->getMessage());
            return null;
        }
    }
    
    private function updateTreeFile($treeOutput) {
        if (!$treeOutput) {
            return false;
        }
        
        $treeFile = IMPORTANT_DIR . '/openclaw-tree.txt';
        
        $header = "# OpenClaw Workspace Tree\n";
        $header .= "# Generiert: " . date('c') . "\n";
        $header .= "# Befehl: tree -a -L 6 " . WORKSPACE . "\n";
        $header .= "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";
        
        try {
            file_put_contents($treeFile, $header . $treeOutput);
            $this->logger->info("openclaw-tree.txt aktualisiert: " . $treeFile);
            return true;
        } catch (Exception $e) {
            $this->logger->error("Fehler beim Schreiben von openclaw-tree.txt: " . $e->getMessage());
            return false;
        }
    }
    
    private function scanDocumentations() {
        $docs = [];
        $workspace = WORKSPACE;
        
        $patterns = ['*.md', '**/*.md'];
        
        foreach ($patterns as $pattern) {
            $globPattern = $workspace . '/' . $pattern;
            $files = glob($globPattern, GLOB_BRACE);
            
            if ($files !== false) {
                foreach ($files as $mdFile) {
                    if (is_file($mdFile) && !is_link($mdFile)) {
                        $relativePath = str_replace($workspace . '/', '', $mdFile);
                        if (strpos($relativePath, 'db/backups') === false && strpos($relativePath, 'node_modules') === false) {
                            $docs[] = [
                                'path' => $relativePath,
                                'hash' => $this->getFileHash($mdFile),
                                'mtime' => filemtime($mdFile)
                            ];
                        }
                    }
                }
            }
        }
        
        return $docs;
    }
    
    private function checkForChanges() {
        $state = $this->loadState();
        $currentDocs = $this->scanDocumentations();
        
        $changes = [];
        $currentHashes = [];
        
        foreach ($currentDocs as $doc) {
            $path = $doc['path'];
            $currentHashes[$path] = $doc['hash'];
            
            if (!isset($state['file_hashes'][$path])) {
                $changes[] = "NEW: $path";
            } elseif ($state['file_hashes'][$path] !== $doc['hash']) {
                $changes[] = "CHANGED: $path";
            }
        }
        
        // Prüfe auf gelöschte Dateien
        foreach ($state['file_hashes'] as $oldPath => $hash) {
            if (!isset($currentHashes[$oldPath])) {
                $changes[] = "DELETED: $oldPath";
            }
        }
        
        return [$changes, $currentHashes];
    }
    
    private function updateDatabases() {
        try {
            $scriptPath = WORKSPACE . '/scripts/update_docs_db.py';
            $cmd = "python3 " . escapeshellarg($scriptPath);
            $descriptorspec = [
                0 => ['pipe', 'r'],
                1 => ['pipe', 'w'],
                2 => ['pipe', 'w']
            ];
            $process = proc_open($cmd, $descriptorspec, $pipes);
            
            if (is_resource($process)) {
                fclose($pipes[0]);
                $stdout = stream_get_contents($pipes[1]);
                fclose($pipes[1]);
                $stderr = stream_get_contents($pipes[2]);
                fclose($pipes[2]);
                $returncode = proc_close($process);
                
                if ($returncode === 0) {
                    $this->logger->info("docs.db aktualisiert");
                    return true;
                } else {
                    $this->logger->error("DB-Update fehlgeschlagen: " . trim($stderr));
                    return false;
                }
            } else {
                $this->logger->error("Konnte update_docs_db.py-Prozess nicht starten");
                return false;
            }
        } catch (Exception $e) {
            $this->logger->error("DB-Update Exception: " . $e->getMessage());
            return false;
        }
    }
    
    private function updateTreeDbV2() {
        try {
            $scriptPath = WORKSPACE . '/scripts/tree_indexer_v2.py';
            $cmd = "python3 " . escapeshellarg($scriptPath);
            $descriptorspec = [
                0 => ['pipe', 'r'],
                1 => ['pipe', 'w'],
                2 => ['pipe', 'w']
            ];
            $process = proc_open($cmd, $descriptorspec, $pipes);
            
            if (is_resource($process)) {
                fclose($pipes[0]);
                $stdout = stream_get_contents($pipes[1]);
                fclose($pipes[1]);
                $stderr = stream_get_contents($pipes[2]);
                fclose($pipes[2]);
                $returncode = proc_close($process);
                
                if ($returncode === 0) {
                    $this->logger->info("tree.db v2 aktualisiert");
                    return true;
                } else {
                    $this->logger->error("Tree-DB v2 fehlgeschlagen: " . trim($stderr));
                    return false;
                }
            } else {
                $this->logger->error("Konnte tree_indexer_v2.py-Prozess nicht starten");
                return false;
            }
        } catch (Exception $e) {
            $this->logger->error("Tree-DB v2 Exception: " . $e->getMessage());
            return false;
        }
    }
    
    private function createBackup() {
        $timestamp = date('Y-m-d_H-i');
        
        foreach (['docs.db', 'tree.db'] as $dbName) {
            $source = DB_DIR . '/' . $dbName;
            if (file_exists($source)) {
                $backupName = $timestamp . '_' . $dbName . '.bak';
                $backupPath = BACKUP_DIR . '/' . $backupName;
                copy($source, $backupPath);
                $this->logger->info("Backup erstellt: $backupName");
            }
        }
        
        return $timestamp;
    }
    
    private function cleanupOldBackups() {
        $cutoff = time() - ($this->retention_days * 24 * 60 * 60);
        $deleted = 0;
        
        foreach (['docs.db', 'tree.db'] as $dbName) {
            $pattern = BACKUP_DIR . '/*_' . $dbName . '.bak';
            $backups = glob($pattern);
            
            if ($backups !== false) {
                foreach ($backups as $backup) {
                    $basename = basename($backup);
                    $parts = explode('_', $basename);
                    if (count($parts) >= 2) {
                        $dateStr = $parts[0];
                        $timeStr = $parts[1];
                        try {
                            $backupTime = strtotime("$dateStr $timeStr");
                            if ($backupTime !== false && $backupTime < $cutoff) {
                                unlink($backup);
                                $deleted++;
                                $this->logger->info("Altes Backup gelöscht: $basename");
                            }
                        } catch (Exception $e) {
                            $this->logger->warn("Konnte Backup-Datum nicht parsen: $basename");
                        }
                    } else {
                        $this->logger->warn("Konnte Backup-Datum nicht parsen: $basename");
                    }
                }
            }
        }
        
        if ($deleted === 0) {
            $this->logger->info("Keine alten Backups zum Löschen");
        } else {
            $this->logger->info("$deleted alte Backups gelöscht (< 3 Tage)");
        }
    }
    
    public function runCycle() {
        $this->logger->info(str_repeat('=', 60));
        $this->logger->info("DB MAINTAINER CYCLE START");
        $this->logger->info(str_repeat('=', 60));
        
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
            $count = 0;
            foreach ($changes as $change) {
                if ($count >= 10) break;
                $this->logger->info("  - $change");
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
        
        if ($lastBackup) {
            $lastBackupTime = strtotime($lastBackup);
            $doBackup = (time() - $lastBackupTime) >= 3600;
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
        
        $this->logger->info(str_repeat('=', 60));
        $this->logger->info("DB MAINTAINER CYCLE END");
        $this->logger->info(str_repeat('=', 60));
    }
}

function main() {
    $maintainer = new DatabaseMaintainer();
    
    try {
        $maintainer->runCycle();
    } catch (Exception $e) {
        $logger = new Logger();
        $logger->error("CRITICAL ERROR: " . $e->getMessage());
        exit(1);
    }
}

main();
