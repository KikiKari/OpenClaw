<?php
// abstraction-provenance: {"artifact_sha256": "b5371c1ef479a3cb8be2687706501f020f6e76bc03d6177816822e4ad7d90902", "source_sha256": "85df6bc74a52c2dd1977cbff1fc1709e56dd7f91c0d7a8ca8ab566fe4e2759ca", "target_language": "php"}
// db_maintainer_fixed.py — portiert nach php
// Quelle: python, OpenClaw@gateway2: .openclaw/tmp/db_maintainer_fixed.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py
/**
 * Database Maintainer Sub-Agent (Fixed)
 * Automated database maintenance with hourly checks, backups (3 days retention),
 * and tree command execution for important/openclaw-tree.txt.
 */

declare(strict_types=1);

// Use OPENCLAW_WORKSPACE env variable if set, otherwise default to /workspace
$workspace = getenv('OPENCLAW_WORKSPACE') ?: '/workspace';
$workspacePath = new SplFileInfo($workspace);
$dbDir = $workspacePath->getRealPath() . '/db';
$backupDir = $dbDir . '/backups';
$logDir = $workspacePath->getRealPath() . '/logs/db-maintainer';
$importantDir = $workspacePath->getRealPath() . '/important';

// Ensure directories exist (create if missing)
foreach ([$backupDir, $logDir, $importantDir] as $dir) {
    if (!is_dir($dir)) {
        mkdir($dir, 0755, true);
    }
}

class Logger
{
    private $logFile;

    public function __construct()
    {
        $today = date('Y-m-d');
        $this->logFile = $GLOBALS['logDir'] . "/{$today}.log";
    }

    public function log(string $level, string $message): void
    {
        $timestamp = date('Y-m-d H:i:s');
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
    private Logger $logger;
    private string $stateFile;
    private int $retentionDays = 3;

    public function __construct()
    {
        $this->logger = new Logger();
        $this->stateFile = $GLOBALS['dbDir'] . '/maintainer_state.json';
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
        $workspace = $GLOBALS['workspacePath']->getRealPath();
        // Try 'tree' command first
        $descriptorspec = [
            0 => ['pipe', 'r'],
            1 => ['pipe', 'w'],
            2 => ['pipe', 'w']
        ];

        $process = proc_open(['tree', '-a', '-L', '6', $workspace], $descriptorspec, $pipes);
        if (is_resource($process)) {
            fclose($pipes[0]);
            $stdout = stream_get_contents($pipes[1]);
            fclose($pipes[1]);
            $stderr = stream_get_contents($pipes[2]);
            fclose($pipes[2]);
            $returnCode = proc_close($process);

            if ($returnCode === 0) {
                $this->logger->info("tree command succeeded");
                return $stdout;
            } else {
                $this->logger->warn("tree command failed (code {$returnCode}): " . trim($stderr));
            }
        } else {
            $this->logger->warn("Could not execute tree command");
        }

        // Fallback using find to list up to depth 6
        $process = proc_open(['find', $workspace, '-maxdepth', '6', '-print'], $descriptorspec, $pipes);
        if (is_resource($process)) {
            fclose($pipes[0]);
            $stdout = stream_get_contents($pipes[1]);
            fclose($pipes[1]);
            $stderr = stream_get_contents($pipes[2]);
            fclose($pipes[2]);
            $returnCode = proc_close($process);

            if ($returnCode === 0) {
                $this->logger->info("fallback find command succeeded");
                return $stdout;
            } else {
                $this->logger->error("fallback find failed: " . trim($stderr));
            }
        } else {
            $this->logger->error("Could not execute find command");
        }

        return null;
    }

    private function updateTreeFile(?string $treeOutput): bool
    {
        if ($treeOutput === null) {
            return false;
        }

        $treeFile = $GLOBALS['importantDir'] . '/openclaw-tree.txt';
        $header = "# OpenClaw Workspace Tree\n# Generated: " . date('c') . "\n# Command: tree -a -L 6 " . $GLOBALS['workspacePath']->getRealPath() . "\n# This file is auto‑generated by db‑maintainer\n\n";

        try {
            file_put_contents($treeFile, $header . $treeOutput);
            $this->logger->info("openclaw-tree.txt updated: {$treeFile}");
            return true;
        } catch (Exception $e) {
            $this->logger->error("Failed to write openclaw-tree.txt: " . $e->getMessage());
            return false;
        }
    }

    private function scanDocumentations(): array
    {
        $docs = [];
        $workspace = $GLOBALS['workspacePath']->getRealPath();

        $patterns = ['*.md', '**/*.md'];
        foreach ($patterns as $pattern) {
            $globPattern = $workspace . '/' . str_replace('**/', '', $pattern);
            $files = glob($globPattern, GLOB_BRACE);
            if ($files === false) {
                continue;
            }

            foreach ($files as $mdFile) {
                $info = new SplFileInfo($mdFile);
                if (!$info->isFile() || $info->isLink()) {
                    continue;
                }

                $relativePath = $info->getPathname();
                $relToWorkspace = substr($relativePath, strlen($workspace) + 1);

                // Skip backups and node_modules
                if (strpos($relToWorkspace, 'db/backups') !== false || strpos($relToWorkspace, 'node_modules') !== false) {
                    continue;
                }

                $docs[] = [
                    'path' => $relToWorkspace,
                    'hash' => $this->getFileHash($mdFile),
                    'mtime' => $info->getMTime()
                ];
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
        $scripts = [
            $GLOBALS['workspacePath']->getRealPath() . '/scripts/update_docs_db.py',
            $GLOBALS['workspacePath']->getRealPath() . '/scripts/tree_indexer_v2.py'
        ];

        foreach ($scripts as $script) {
            $scriptInfo = new SplFileInfo($script);
            if (!$scriptInfo->isFile()) {
                $this->logger->error("Script not found: {$script}");
                return false;
            }

            $process = proc_open(['python3', $script], [
                0 => ['pipe', 'r'],
                1 => ['pipe', 'w'],
                2 => ['pipe', 'w']
            ], $pipes);

            if (!is_resource($process)) {
                $this->logger->error("Could not execute script: {$script}");
                return false;
            }

            fclose($pipes[0]);
            $stdout = stream_get_contents($pipes[1]);
            fclose($pipes[1]);
            $stderr = stream_get_contents($pipes[2]);
            fclose($pipes[2]);
            $returnCode = proc_close($process);

            if ($returnCode === 0) {
                $this->logger->info("{$scriptInfo->getFilename()} succeeded");
            } else {
                $this->logger->error("{$scriptInfo->getFilename()} failed: " . trim($stderr));
                return false;
            }
        }

        return true;
    }

    private function createBackup(): string
    {
        $timestamp = date('Y-m-d_H-i');
        $dbNames = ['docs.db', 'tree.db'];

        foreach ($dbNames as $dbName) {
            $source = $GLOBALS['dbDir'] . '/' . $dbName;
            if (file_exists($source)) {
                $backupName = "{$timestamp}_{$dbName}.bak";
                $backupPath = $GLOBALS['backupDir'] . '/' . $backupName;
                copy($source, $backupPath);
                $this->logger->info("Backup created: {$backupName}");
            }
        }

        return $timestamp;
    }

    private function cleanupOldBackups(): void
    {
        $cutoff = time() - ($this->retentionDays * 24 * 60 * 60);
        $deleted = 0;
        $dbNames = ['docs.db', 'tree.db'];

        foreach ($dbNames as $dbName) {
            $globPattern = $GLOBALS['backupDir'] . "/*_{$dbName}.bak";
            $backups = glob($globPattern);
            if ($backups === false) {
                continue;
            }

            foreach ($backups as $backup) {
                try {
                    $parts = explode('_', basename($backup));
                    if (count($parts) < 2) {
                        $this->logger->warn("Could not parse backup date: " . basename($backup));
                        continue;
                    }

                    $datePart = $parts[0];
                    $timePart = $parts[1];
                    $backupTimeStr = $datePart . '_' . $timePart;
                    $backupTime = DateTime::createFromFormat('Y-m-d_H-i', $backupTimeStr);
                    if (!$backupTime) {
                        $this->logger->warn("Could not parse backup date: " . basename($backup));
                        continue;
                    }

                    if ($backupTime->getTimestamp() < $cutoff) {
                        unlink($backup);
                        $deleted++;
                        $this->logger->info("Deleted old backup: " . basename($backup));
                    }
                } catch (Exception $e) {
                    $this->logger->warn("Could not parse backup date: " . basename($backup));
                }
            }
        }

        if ($deleted === 0) {
            $this->logger->info("No old backups to delete");
        } else {
            $this->logger->info("Deleted {$deleted} old backups (> {$this->retentionDays} days)");
        }
    }

    public function runCycle(): void
    {
        $this->logger->info(str_repeat('=', 60));
        $this->logger->info("DB Maintenance cycle start");
        $this->logger->info(str_repeat('=', 60));

        $state = $this->loadState();

        // Tree command and update file
        $this->logger->info("Running tree command (depth 6)...");
        $treeOutput = $this->runTreeCommand();
        if ($treeOutput !== null) {
            $this->updateTreeFile($treeOutput);
            $state['last_tree_update'] = date('c');
        }

        // DB updates
        $this->logger->info("Updating docs.db and tree.db...");
        if ($this->updateDatabases()) {
            $this->logger->info("Databases updated");
        }

        // Check for docs changes and maybe trigger DB update (already done above)
        [$changes, $currentHashes] = $this->checkForChanges();
        if (!empty($changes)) {
            $this->logger->info("Found " . count($changes) . " docs changes");
            foreach (array_slice($changes, 0, 10) as $c) {
                $this->logger->info($c);
            }
        }

        // Save state
        $state['file_hashes'] = $currentHashes;
        $this->saveState($state);
    }
}

// Main execution
$maintainer = new DatabaseMaintainer();
$maintainer->runCycle();
