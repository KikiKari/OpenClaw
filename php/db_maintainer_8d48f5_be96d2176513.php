<?php
// abstraction-provenance: {"artifact_sha256": "c3376fc28b297ee7b61880359097d4cd77c3cf0bf40495d61d8914572e057155", "source_sha256": "8d48f51942bb1c171bbd41e0696beb0722cb4b94d6596233f54b32928b645086", "target_language": "php"}
// db_maintainer.py — portiert nach php
// Quelle: python, OpenClaw@gateway2:scripts/db_maintainer.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Database Maintainer Sub-Agent
 * Automated database maintenance with 30min checks, hourly backups (3 days retention),
 * band tree command execution for important/openclaw-tree.txt
 */

$WORKSPACE = getenv('OPENCLAW_WORKSPACE') ?: dirname(dirname(__FILE__));
$DB_DIR = $WORKSPACE;
$BACKUP_DIR = $WORKSPACE . '/db/backups';
$LOG_DIR = $WORKSPACE . '/logs/db-maintainer';
$IMPORTANT_DIR = $WORKSPACE . '/important';

// Verzeichnisse erstellen
@mkdir($BACKUP_DIR, 0777, true);
@mkdir($LOG_DIR, 0777, true);
@mkdir($IMPORTANT_DIR, 0777, true);

class Logger {
    private $log_file;
    
    public function __construct() {
        $today = date('Y-m-d');
        $this->log_file = $GLOBALS['LOG_DIR'] . "/{$today}.log";
    }
    
    public function log($level, $message) {
        $timestamp = date('Y-m-d H:i:s');
        $line = "[{$timestamp}] [{$level}] {$message}\n";
        echo $line;
        file_put_contents($this->log_file, $line, FILE_APPEND | LOCK_EX);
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
        $this->state_file = $GLOBALS['DB_DIR'] . '/maintainer_state.json';
    }
    
    public function loadState() {
        if (file_exists($this->state_file)) {
            $content = file_get_contents($this->state_file);
            $data = json_decode($content, true);
            return $data ?: [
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
    
    public function saveState($state) {
        file_put_contents($this->state_file, json_encode($state, JSON_PRETTY_PRINT));
    }
    
    public function getFileHash($filepath) {
        if (!file_exists($filepath)) return null;
        return md5_file($filepath);
    }
    
    private function pythonTreeFallback($max_depth = 8) {
        $root = $GLOBALS['WORKSPACE'];
        $lines = [$root];
        
        $walk = function($dirpath, $prefix, $depth) use (&$lines, &$walk, $max_depth, $root) {
            if ($depth > $max_depth) return;
            
            $entries = [];
            if (is_dir($dirpath) && is_readable($dirpath)) {
                $handle = opendir($dirpath);
                while (($entry = readdir($handle)) !== false) {
                    if ($entry === '.' || $entry === '..') continue;
                    $entries[] = $entry;
                }
                closedir($handle);
                sort($entries);
            }
            
            foreach ($entries as $i => $entry) {
                $fullPath = $dirpath . '/' . $entry;
                $isLast = ($i === count($entries) - 1);
                $connector = $isLast ? '└── ' : '├── ';
                $lines[] = $prefix . $connector . $entry;
                
                if (is_dir($fullPath) && !is_link($fullPath)) {
                    $extension = $isLast ? '    ' : '│   ';
                    $walk($fullPath, $prefix . $extension, $depth + 1);
                }
            }
        };
        
        $walk($root, '', 1);
        return implode("\n", $lines) . "\n";
    }
    
    public function runTreeCommand() {
        try {
            $descriptorspec = [
                0 => ["pipe", "r"],
                1 => ["pipe", "w"],
                2 => ["pipe", "w"]
            ];
            
            $process = proc_open(
                'tree -a -L 8 ' . escapeshellarg($GLOBALS['WORKSPACE']),
                $descriptorspec,
                $pipes
            );
            
            if (is_resource($process)) {
                fclose($pipes[0]);
                $output = stream_get_contents($pipes[1]);
                $error = stream_get_contents($pipes[2]);
                fclose($pipes[1]);
                fclose($pipes[2]);
                
                $return_value = proc_close($process);
                
                if ($return_value === 0) {
                    $this->logger->info("tree -a -L 8 erfolgreich ausgeführt");
                    return $output;
                } else {
                    $this->logger->warn("tree command fehlgeschlagen: " . trim($error) . " – nutze Python-Fallback");
                    return $this->pythonTreeFallback();
                }
            }
        } catch (Exception $e) {
            $this->logger->warn("tree-Binary nicht installiert – nutze Python-Fallback");
            return $this->pythonTreeFallback();
        } catch (Throwable $e) {
            $this->logger->error("tree command Exception: " . $e->getMessage());
            return null;
        }
        
        return null;
    }
    
    public function updateTreeFile($tree_output) {
        if (!$tree_output) return false;
        
        $tree_file = $GLOBALS['IMPORTANT_DIR'] . '/openclaw-tree.txt';
        $header = "# OpenClaw Workspace Tree\n" .
                  "# Generiert: " . date('c') . "\n" .
                  "# Befehl: tree -a -L 8 " . $GLOBALS['WORKSPACE'] . "\n" .
                  "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";
        
        try {
            file_put_contents($tree_file, $header . $tree_output);
            $this->logger->info("openclaw-tree.txt aktualisiert: " . $tree_file);
            return true;
        } catch (Exception $e) {
            $this->logger->error("Fehler beim Schreiben von openclaw-tree.txt: " . $e->getMessage());
            return false;
        }
    }
    
    public function scanDocumentations() {
        $docs = [];
        $workspace = $GLOBALS['WORKSPACE'];
        
        // Rekursiv alle .md Dateien finden
        $iterator = new RecursiveIteratorIterator(
            new RecursiveDirectoryIterator($workspace, RecursiveDirectoryIterator::SKIP_DOTS),
            RecursiveIteratorIterator::SELF_FIRST
        );
        
        foreach ($iterator as $file) {
            if ($file->isFile() && $file->getExtension() === 'md') {
                $relativePath = str_replace($workspace . '/', '', $file->getPathname());
                
                // Filter für bestimmte Pfade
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
    
    public function checkForChanges() {
        $state = $this->loadState();
        $current_docs = $this->scanDocumentations();
        
        $changes = [];
        $current_hashes = [];
        
        foreach ($current_docs as $doc) {
            $path = $doc['path'];
            $current_hashes[$path] = $doc['hash'];
            
            if (!isset($state['file_hashes'][$path])) {
                $changes[] = "NEW: {$path}";
            } elseif ($state['file_hashes'][$path] !== $doc['hash']) {
                $changes[] = "CHANGED: {$path}";
            }
        }
        
        // Prüfe auf gelöschte Dateien
        foreach ($state['file_hashes'] as $old_path => $hash) {
            if (!isset($current_hashes[$old_path])) {
                $changes[] = "DELETED: {$old_path}";
            }
        }
        
        return [$changes, $current_hashes];
    }
    
    public function updateDatabases() {
        try {
            $script = $GLOBALS['WORKSPACE'] . '/scripts/update_docs_db.py';
            $command = 'python3 ' . escapeshellarg($script);
            
            $descriptorspec = [
                0 => ["pipe", "r"],
                1 => ["pipe", "w"],
                2 => ["pipe", "w"]
            ];
            
            $process = proc_open($command, $descriptorspec, $pipes);
            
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
                    $this->logger->error("DB-Update fehlgeschlagen: " . $error);
                    return false;
                }
            }
        } catch (Exception $e) {
            $this->logger->error("DB-Update Exception: " . $e->getMessage());
            return false;
        }
        
        return false;
    }
    
    public function updateTreeDbV2() {
        try {
            $script = $GLOBALS['WORKSPACE'] . '/scripts/tree_indexer_v2.py';
            $command = 'python3 ' . escapeshellarg($script);
            
            $descriptorspec = [
                0 => ["pipe", "r"],
                1 => ["pipe", "w"],
                2 => ["pipe", "w"]
            ];
            
            $process = proc_open($command, $descriptorspec, $pipes);
            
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
                    $this->logger->error("Tree-DB v2 fehlgeschlagen: " . $error);
                    return false;
                }
            }
        } catch (Exception $e) {
            $this->logger->error("Tree-DB v2 Exception: " . $e->getMessage());
            return false;
        }
        
        return false;
    }
    
    public function createBackup() {
        $timestamp = date('Y-m-d_H-i');
        
        foreach (['docs.db', 'tree.db'] as $db_name) {
            $source = $GLOBALS['DB_DIR'] . '/' . $db_name;
            if (file_exists($source)) {
                $backup_name = "{$timestamp}_{$db_name}.bak";
                $backup_path = $GLOBALS['BACKUP_DIR'] . '/' . $backup_name;
                copy($source, $backup_path);
                $this->logger->info("Backup erstellt: {$backup_name}");
            }
        }
        
        return $timestamp;
    }
    
    public function cleanupOldBackups() {
        $cutoff = new DateTime("-{$this->retention_days} days");
        $deleted = 0;
        
        foreach (['docs.db', 'tree.db'] as $db_name) {
            $pattern = $GLOBALS['BACKUP_DIR'] . "/*_{$db_name}.bak";
            $backups = glob($pattern);
            
            foreach ($backups as $backup) {
                $filename = basename($backup);
                try {
                    $parts = explode('_', $filename);
                    if (count($parts) >= 2) {
                        $date_part = $parts[0];
                        $time_part = $parts[1];
                        $backup_time_str = "{$date_part}_{$time_part}";
                        $backup_time = DateTime::createFromFormat('Y-m-d_H-i', $backup_time_str);
                        
                        if ($backup_time && $backup_time < $cutoff) {
                            unlink($backup);
                            $deleted++;
                            $this->logger->info("Altes Backup gelöscht: {$filename}");
                        }
                    }
                } catch (Exception $e) {
                    $this->logger->warn("Konnte Backup-Datum nicht parsen: {$filename}");
                }
            }
        }
        
        if ($deleted == 0) {
            $this->logger->info("Keine alten Backups zum Löschen");
        } else {
            $this->logger->info("{$deleted} alte Backups gelöscht (< 3 Tage)");
        }
    }
    
    public function runCycle() {
        $this->logger->info(str_repeat("=", 60));
        $this->logger->info("DB MAINTAINER CYCLE START");
        $this->logger->info(str_repeat("=", 60));
        
        $state = $this->loadState();
        
        // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        $this->logger->info("Führe tree -a -L 8 aus...");
        $tree_output = $this->runTreeCommand();
        if ($tree_output) {
            $this->updateTreeFile($tree_output);
            $state['last_tree_update'] = date('c');
        }
        
        // 2. tree.db aktualisieren (intern v2)
        $this->logger->info("Aktualisiere tree.db v2...");
        $this->updateTreeDbV2();
        
        // 3. Änderungen prüfen
        $this->logger->info("Prüfe auf Dokumentations-Änderungen...");
        list($changes, $current_hashes) = $this->checkForChanges();
        
        if (!empty($changes)) {
            $this->logger->info(count($changes) . " Änderungen gefunden:");
            $display_count = min(10, count($changes));
            for ($i = 0; $i < $display_count; $i++) {
                $this->logger->info("  - {$changes[$i]}");
            }
            if (count($changes) > 10) {
                $this->logger->info("  ... und " . (count($changes) - 10) . " weitere");
            }
            
            // 4. docs.db aktualisieren
            $this->logger->info("Aktualisiere docs.db...");
            if ($this->updateDatabases()) {
                $state['last_check'] = date('c');
                $state['file_hashes'] = $current_hashes;
            }
        } else {
            $this->logger->info("Keine Dokumentations-Änderungen gefunden");
        }
        
        // 5. Prüfe ob Backup fällig (stündlich)
        $last_backup = $state['last_backup'] ?? null;
        $do_backup = false;
        
        if ($last_backup) {
            $last_backup_time = new DateTime($last_backup);
            $interval = (new DateTime())->diff($last_backup_time);
            $hours_diff = $interval->h + ($interval->days * 24);
            $do_backup = $hours_diff >= 1;
        } else {
            $do_backup = true;
        }
        
        if ($do_backup) {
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

function main() {
    $maintainer = new DatabaseMaintainer();
    
    try {
        $maintainer->runCycle();
    } catch (Exception $e) {
        $maintainer->logger->error("CRITICAL ERROR: " . $e->getMessage());
        exit(1);
    } catch (Throwable $e) {
        $maintainer->logger->error("CRITICAL ERROR: " . $e->getMessage());
        exit(1);
    }
}

main();
