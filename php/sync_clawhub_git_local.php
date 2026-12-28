<?php
// abstraction-provenance: {"artifact_sha256": "7ad3e8f079a16a8af03809888da78129380271d78ed3e48c16baf154ae90b4e4", "source_sha256": "1bde9ce66616d24f21a9092c84abb4b447779e6077ec9035f2df678b92bb76f4", "target_language": "php"}
// sync_clawhub_git_local.py — portiert nach php
// Quelle: python, workspace@local:scripts/sync_clawhub_git_local.py
// auch in: workspace@local:scripts/sync_clawhub_git.py
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
/**
 * Bidirektionale ClawHub ↔ Git Synchronisation
 */

declare(strict_types=1);

// Konfiguration
$workspaceDir = dirname(__DIR__, 2);
$clawhubDir = $workspaceDir . '/skills';
$gitDir = $workspaceDir . '/git/skills';
$backupDir = $workspaceDir . '/backups/sync';
$logFile = $workspaceDir . '/logs/sync-agent.log';

// Erstelle Verzeichnisse
mkdir($gitDir, 0755, true);
mkdir($backupDir, 0755, true);
mkdir(dirname($logFile), 0755, true);

// Logging
function logMessage(string $message, string $level = "INFO"): void {
    global $logFile;
    $timestamp = date('Y-m-d H:i:s');
    $entry = "[{$timestamp}] [{$level}] {$message}";
    echo $entry . PHP_EOL;
    file_put_contents($logFile, $entry . PHP_EOL, FILE_APPEND | LOCK_EX);
}

// Validierung
function validateSkill(string $skillDir): bool {
    /** Prüft Skill-Struktur - SKILL.md required, scripts/ optional */
    if (!file_exists($skillDir . '/SKILL.md')) {
        logMessage("Validation failed: " . basename($skillDir) . " missing SKILL.md", "ERROR");
        return false;
    }
    return true;
}

// Backup
function createBackup(string $source, string $skillName): bool {
    /** Erstellt Backup eines Skills */
    $timestamp = date('Ymd_His');
    $backupPath = $GLOBALS['backupDir'] . '/' . $skillName . '_' . $timestamp;
    
    // Backup verzeichnis löschen falls es existiert
    if (is_dir($backupPath)) {
        try {
            deleteDir($backupPath);
            logMessage("Removed existing backup: {$backupPath}");
        } catch (Exception $e) {
            logMessage("Failed to remove existing backup {$backupPath}: " . $e->getMessage(), "ERROR");
            return false;
        }
    }
    
    try {
        copyDir($source, $backupPath);
        logMessage("Backup created: {$backupPath}");
        return true;
    } catch (Exception $e) {
        logMessage("Backup failed: " . $e->getMessage(), "ERROR");
        return false;
    }
}

// Hash-Vergleich
function getFileHash(string $filePath): string {
    /** SHA256-Hash einer Datei */
    return hash_file('sha256', $filePath);
}

// Sync Richtung ClawHub → Git
function syncToGit(string $skillName, bool $dryRun = true, bool $force = false): bool {
    $source = $GLOBALS['clawhubDir'] . '/' . $skillName;
    $target = $GLOBALS['gitDir'] . '/' . $skillName;
    
    if (!validateSkill($source)) {
        return false;
    }
    
    // Backup vor Änderungen (nur wenn target existiert)
    if (!$dryRun && !$force && is_dir($target)) {
        createBackup($target, $skillName);
    }
    
    // Änderungen erkennen
    $changes = [];
    $sourceIterator = new RecursiveIteratorIterator(
        new RecursiveDirectoryIterator($source, RecursiveDirectoryIterator::SKIP_DOTS),
        RecursiveIteratorIterator::SELF_FIRST
    );
    
    foreach ($sourceIterator as $file) {
        if ($file->isFile()) {
            $relPath = substr($file->getPathname(), strlen($source) + 1);
            $srcFile = $file->getPathname();
            $tgtFile = $target . '/' . $relPath;
            
            // Vergleich
            if (!file_exists($tgtFile)) {
                $changes[] = "ADD " . $relPath;
            } elseif (getFileHash($srcFile) !== getFileHash($tgtFile)) {
                $changes[] = "UPDATE " . $relPath;
            }
        }
    }
    
    // Dry-Run Report
    if ($dryRun) {
        logMessage("DRY-RUN: {$skillName} - " . count($changes) . " changes");
        foreach ($changes as $change) {
            logMessage("  {$change}");
        }
        return true;
    }
    
    // Echte Synchronisation
    logMessage("SYNC: {$skillName} - Applying " . count($changes) . " changes");
    if (is_dir($target)) {
        deleteDir($target);
    }
    copyDir($source, $target, ['.git']);
    logMessage("SYNC: {$skillName} - Complete");
    return true;
}

// Sync Richtung Git → ClawHub
function syncToClawhub(string $skillName, bool $dryRun = true, bool $force = false): bool {
    $source = $GLOBALS['gitDir'] . '/' . $skillName;
    $target = $GLOBALS['clawhubDir'] . '/' . $skillName;
    
    if (!validateSkill($source)) {
        return false;
    }
    
    // Backup vor Änderungen (nur wenn target existiert)
    if (!$dryRun && !$force && is_dir($target)) {
        createBackup($target, $skillName);
    }

    // Änderungen erkennen (gleiche Logik wie oben)
    $changes = [];
    $sourceIterator = new RecursiveIteratorIterator(
        new RecursiveDirectoryIterator($source, RecursiveDirectoryIterator::SKIP_DOTS),
        RecursiveIteratorIterator::SELF_FIRST
    );
    
    foreach ($sourceIterator as $file) {
        if ($file->isFile()) {
            $relPath = substr($file->getPathname(), strlen($source) + 1);
            $srcFile = $file->getPathname();
            $tgtFile = $target . '/' . $relPath;

            if (!file_exists($tgtFile)) {
                $changes[] = "ADD " . $relPath;
            } elseif (getFileHash($srcFile) !== getFileHash($tgtFile)) {
                $changes[] = "UPDATE " . $relPath;
            }
        }
    }

    // Dry-Run Report
    if ($dryRun) {
        logMessage("DRY-RUN: {$skillName} - " . count($changes) . " changes");
        foreach ($changes as $change) {
            logMessage("  {$change}");
        }
        return true;
    }

    // Echte Synchronisation
    logMessage("SYNC: {$skillName} - Applying " . count($changes) . " changes");
    if (is_dir($target)) {
        deleteDir($target);
    }
    copyDir($source, $target, ['.git']);
    logMessage("SYNC: {$skillName} - Complete");
    return true;
}

// Hilfsfunktionen
function deleteDir(string $dir): void {
    if (!is_dir($dir)) {
        return;
    }
    $items = array_diff(scandir($dir), ['.', '..']);
    foreach ($items as $item) {
        $path = $dir . '/' . $item;
        if (is_dir($path)) {
            deleteDir($path);
        } else {
            unlink($path);
        }
    }
    rmdir($dir);
}

function copyDir(string $source, string $target, array $ignore = []): void {
    if (!is_dir($source)) {
        throw new Exception("Source directory does not exist: {$source}");
    }
    
    if (!is_dir($target)) {
        mkdir($target, 0755, true);
    }
    
    $items = array_diff(scandir($source), ['.', '..']);
    foreach ($items as $item) {
        if (in_array($item, $ignore)) {
            continue;
        }
        
        $sourcePath = $source . '/' . $item;
        $targetPath = $target . '/' . $item;
        
        if (is_dir($sourcePath)) {
            copyDir($sourcePath, $targetPath, $ignore);
        } else {
            copy($sourcePath, $targetPath);
        }
    }
}

// Hauptfunktion
function main(): void {
    $args = $_SERVER['argv'];
    array_shift($args); // Skriptname entfernen
    
    $direction = null;
    $skill = null;
    $dryRun = false;
    $force = false;
    
    // Argumente parsen
    for ($i = 0; $i < count($args); $i++) {
        switch ($args[$i]) {
            case '--direction':
                $direction = $args[++$i];
                break;
            case '--skill':
                $skill = $args[++$i];
                break;
            case '--dry-run':
                $dryRun = true;
                break;
            case '--force':
                $force = true;
                break;
        }
    }
    
    if (!$skill || !$direction) {
        echo "Usage: php sync_clawhub_git_local.php --skill <name> --direction <to-git|to-clawhub> [--dry-run] [--force]" . PHP_EOL;
        exit(1);
    }
    
    logMessage("Starting sync: {$skill} ({$direction})");
    
    if ($direction === 'to-git') {
        $success = syncToGit($skill, $dryRun, $force);
    } elseif ($direction === 'to-clawhub') {
        $success = syncToClawhub($skill, $dryRun, $force);
    } else {
        logMessage("Invalid direction: {$direction}", "ERROR");
        exit(1);
    }
    
    if (!$success) {
        logMessage("Sync failed", "ERROR");
        exit(1);
    }
    
    logMessage("Sync completed");
}

main();
