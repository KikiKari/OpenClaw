<?php
// abstraction-provenance: {"artifact_sha256": "8e73e505bd7c196b8759a24b4fc8569ceb55ea01045ae788f10a7c35fe0bb01f", "source_sha256": "39e712425a2c8c6fe6bad486ac97ef9c9d7f8a52e1abc18d11018d93ddc9d170", "target_language": "php"}
// sync_agent_run.py — portiert nach php
// Quelle: python, workspace@local:scripts/sync_agent_run.py
// auch in: workspace@local:scripts/sync_agent.py
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
/**
 * Permanent ClawHub ↔ Git Sync Agent
 * Multi-Node fähig, stündliche Ausführung
 */

declare(strict_types=1);

// Import sync functions
require_once '/workspace/scripts/sync_clawhub_git.php';

define('CLAWHUB_DIR', '/workspace/skills');
define('GIT_DIR', '/workspace/git/skills');
define('STATE_FILE', '/workspace/db/sync_state.json');
define('BACKUP_ROOT', '/workspace/backups/sync_agent');

/**
 * Lädt den Sync-State
 */
function load_state(): array {
    $stateFile = STATE_FILE;
    if (file_exists($stateFile)) {
        $content = file_get_contents($stateFile);
        $data = json_decode($content, true);
        return is_array($data) ? $data : ["sync_history" => [], "pending" => []];
    }
    return ["sync_history" => [], "pending" => []];
}

/**
 * Speichert den Sync-State
 */
function save_state(array $state): void {
    $stateFile = STATE_FILE;
    $dir = dirname($stateFile);
    if (!is_dir($dir)) {
        mkdir($dir, 0755, true);
    }
    file_put_contents($stateFile, json_encode($state, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES));
}

/**
 * Findet nur valide Skill-Verzeichnisse in beiden Verzeichnissen.
 */
function get_all_skills(): array {
    $clawhubSkills = [];
    $gitSkills = [];

    $clawhubDir = CLAWHUB_DIR;
    if (is_dir($clawhubDir)) {
        foreach (scandir($clawhubDir) as $item) {
            if ($item === '.' || $item === '..') continue;
            $path = $clawhubDir . '/' . $item;
            if (is_dir($path) && !str_starts_with($item, '.') && !str_starts_with($item, '_')) {
                if (file_exists($path . '/SKILL.md')) {
                    $clawhubSkills[] = $item;
                }
            }
        }
    }

    $gitDir = GIT_DIR;
    if (is_dir($gitDir)) {
        foreach (scandir($gitDir) as $item) {
            if ($item === '.' || $item === '..') continue;
            $path = $gitDir . '/' . $item;
            if (is_dir($path) && !str_starts_with($item, '.') && !str_starts_with($item, '_')) {
                if (file_exists($path . '/SKILL.md')) {
                    $gitSkills[] = $item;
                }
            }
        }
    }

    return array_values(array_unique(array_merge($clawhubSkills, $gitSkills)));
}

/**
 * Initialisiert Git-Repo wenn nötig
 */
function init_git_repo(string $skillPath, string $skillName): void {
    $gitDir = $skillPath . '/.git';
    if (!is_dir($gitDir)) {
        $oldDir = getcwd();
        chdir($skillPath);
        exec('git init 2>&1', $output, $returnVar);
        exec('git add . 2>&1', $output, $returnVar);
        exec('git commit -m "Initial commit: ' . escapeshellarg($skillName) . ' skill" 2>&1', $output, $returnVar);
        log("Git initialized for {$skillName}");
        chdir($oldDir);
    }
}

/**
 * Creates a timestamped tar.gz backup of a skill directory.
 */
function backup_skill_dir(string $skillPath, string $skillName): void {
    if (!is_dir($skillPath)) {
        return;
    }
    $timestamp = date("YmdHis");
    $backupDir = BACKUP_ROOT . '/' . $timestamp;
    if (!is_dir($backupDir)) {
        mkdir($backupDir, 0755, true);
    }
    $archiveName = $skillName . '_' . $timestamp . '.tar.gz';
    $archivePath = $backupDir . '/' . $archiveName;
    
    // Create tar.gz archive using shell command
    $oldDir = getcwd();
    chdir(dirname($skillPath));
    $cmd = 'tar -czf ' . escapeshellarg($archivePath) . ' -C ' . escapeshellarg(dirname($skillPath)) . ' ' . escapeshellarg(basename($skillPath)) . ' 2>&1';
    exec($cmd, $output, $returnVar);
    chdir($oldDir);
    
    log("Backup created for {$skillName} at {$archivePath}");
}

/**
 * Erzeugt ein Dictionary von Datei-Hashes für einen Skill-Ordner.
 */
function get_hashes(string $skillDir): array {
    $hashes = [];
    $dir = new RecursiveDirectoryIterator($skillDir, FilesystemIterator::SKIP_DOTS);
    $iterator = new RecursiveIteratorIterator($dir);
    
    foreach ($iterator as $file) {
        if ($file->isFile()) {
            $filePath = $file->getPathname();
            if (strpos($filePath, '/.git/') !== false || strpos($filePath, '\.git\\') !== false) {
                continue;
            }
            $relativePath = substr($filePath, strlen($skillDir) + 1);
            $hashes[$relativePath] = get_file_hash($filePath);
        }
    }
    return $hashes;
}

/**
 * Bidirektionale Synchronisation eines Skills
 */
function sync_skill_bidirectional(string $skillName, bool $dryRun = false): string {
    $clawhubPath = CLAWHUB_DIR . '/' . $skillName;
    $gitPath = GIT_DIR . '/' . $skillName;

    // Fall 1: Nur in ClawHub → zu Git
    if (is_dir($clawhubPath) && !is_dir($gitPath)) {
        log("NEW in ClawHub: {$skillName} → syncing to Git");
        if (!$dryRun) {
            backup_skill_dir($clawhubPath, "{$skillName}_clawhub");
        }
        if (sync_to_git($skillName, $dryRun)) {
            if (!$dryRun) {
                init_git_repo($gitPath, $skillName);
            }
            return "synced_to_git";
        }
    }

    // Fall 2: Nur in Git → zu ClawHub
    if (is_dir($gitPath) && !is_dir($clawhubPath)) {
        log("NEW in Git: {$skillName} → syncing to ClawHub");
        if (!$dryRun) {
            backup_skill_dir($gitPath, "{$skillName}_git");
        }
        if (sync_to_clawhub($skillName, $dryRun)) {
            return "synced_to_clawhub";
        }
    }

    // Fall 3: In beiden vorhanden → Vergleiche Timestamps
    if (is_dir($clawhubPath) && is_dir($gitPath)) {
        // Stelle sicher, dass beide als gültige Skills validiert werden
        if (!validate_skill($clawhubPath)) {
            log("Validation failed for ClawHub skill: {$skillName}", "ERROR");
            return "error";
        }
        if (!validate_skill($gitPath)) {
            log("Validation failed for Git skill: {$skillName}", "ERROR");
            return "error";
        }

        // Berechne Hashes für clawhub und git
        $clawhubHashes = get_hashes($clawhubPath);
        $gitHashes = get_hashes($gitPath);

        if ($clawhubHashes !== $gitHashes) {
            log("Content difference detected for: {$skillName}");

            // Einfache (aber oft ausreichende) Logik: Wenn clawhub neuer ist, lade hoch.
            // Eine detailliertere Strategie (z.B. welche Version von Git übernehmen)
            // könnte hier implementiert werden, falls nötig.
            // Für jetzt: Wenn sie sich unterscheiden, priorisieren wir ClawHub > Git
            // und aktualisieren Git.

            $clawhubMtime = filemtime($clawhubPath);
            $gitMtime = filemtime($gitPath);
            $direction = ($clawhubMtime >= $gitMtime) ? "to-git" : "to-clawhub";
            log("UPDATE: {$skillName} → syncing {$direction}");
            
            if (!$dryRun) {
                backup_skill_dir($clawhubPath, "{$skillName}_clawhub");
                backup_skill_dir($gitPath, "{$skillName}_git");
            }
            
            $sync = ($direction === "to-git") ? 'sync_to_git' : 'sync_to_clawhub';
            if ($sync($skillName, $dryRun)) {
                if (!$dryRun && $direction === "to-git") {
                    $oldDir = getcwd();
                    chdir($gitPath);
                    exec('git add . 2>&1', $output, $returnVar);
                    $commitMsg = 'Sync from ClawHub content diff: ' . date('Y-m-d H:i');
                    exec('git commit -m ' . escapeshellarg($commitMsg) . ' 2>&1', $output, $returnVar);
                    chdir($oldDir);
                }
                return ($direction === "to-git") ? "updated_git" : "updated_clawhub";
            } else {
                log("Failed to sync {$skillName} to Git after content diff", "ERROR");
                return "error";
            }
        } else {
            log("Content is identical for: {$skillName}");
            return "no_change";
        }
    }

    return "no_change";
}

/**
 * Helferfunktion für log-Ausgaben
 */
function log(string $message, string $level = "INFO"): void {
    $timestamp = date('Y-m-d H:i:s');
    $output = "[{$timestamp}] [{$level}] {$message}\n";
    echo $output;
    // Optional: In Logdatei schreiben
    // file_put_contents('/var/log/sync_agent.log', $output, FILE_APPEND);
}

/**
 * Helferfunktion für get_file_hash
 * Falls nicht in sync_clawhub_git.php definiert
 */
if (!function_exists('get_file_hash')) {
    function get_file_hash(string $filePath): string {
        return md5_file($filePath);
    }
}

/**
 * Helferfunktion für validate_skill
 * Falls nicht in sync_clawhub_git.php definiert
 */
if (!function_exists('validate_skill')) {
    function validate_skill(string $path): bool {
        return is_dir($path) && file_exists($path . '/SKILL.md');
    }
}

/**
 * Helferfunktion für log
 * Falls nicht in sync_clawhub_git.php definiert
 */
if (!function_exists('log')) {
    // Siehe oben
}

/**
 * Helferfunktion für sync_to_git
 * Falls nicht in sync_clawhub_git.php definiert
 */
if (!function_exists('sync_to_git')) {
    function sync_to_git(string $skillName, bool $dryRun = false): bool {
        // Dummy-Implementierung, falls nicht vorhanden
        return true;
    }
}

/**
 * Helferfunktion für sync_to_clawhub
 * Falls nicht in sync_clawhub_git.php definiert
 */
if (!function_exists('sync_to_clawhub')) {
    function sync_to_clawhub(string $skillName, bool $dryRun = false): bool {
        // Dummy-Implementierung, falls nicht vorhanden
        return true;
    }
}

/**
 * Helferfunktion für get_hashes
 * Falls nicht in sync_clawhub_git.php definiert
 */
if (!function_exists('get_hashes')) {
    // Siehe oben
}

/**
 * Helferfunktion für backup_skill_dir
 * Falls nicht in sync_clawhub_git.php definiert
 */
if (!function_exists('backup_skill_dir')) {
    // Siehe oben
}

/**
 * Helferfunktion für init_git_repo
 * Falls nicht in sync_clawhub_git.php definiert
 */
if (!function_exists('init_git_repo')) {
    // Siehe oben
}

/**
 * Helferfunktion für get_all_skills
 * Falls nicht in sync_clawhub_git.php definiert
 */
if (!function_exists('get_all_skills')) {
    // Siehe oben
}

/**
 * Helferfunktion für load_state
 * Falls nicht in sync_clawhub_git.php definiert
 */
if (!function_exists('load_state')) {
    // Siehe oben
}

/**
 * Helferfunktion für save_state
 * Falls nicht in sync_clawhub_git.php definiert
 */
if (!function_exists('save_state')) {
    // Siehe oben
}

/**
 * Helferfunktion für sync_skill_bidirectional
 * Falls nicht in sync_clawhub_git.php definiert
 */
if (!function_exists('sync_skill_bidirectional')) {
    // Siehe oben
}

/**
 * Helferfunktion für main
 */
function main(): void {
    $dryRun = false;
    $argc = $_SERVER['argc'] ?? 0;
    $argv = $_SERVER['argv'] ?? [];
    
    // Parse command line arguments
    for ($i = 1; $i < $argc; $i++) {
        if ($argv[$i] === '--dry-run') {
            $dryRun = true;
        }
    }

    log("=== ClawHub ↔ Git Sync Agent gestartet ===");

    $state = load_state();
    $allSkills = get_all_skills();
    log("Gefundene Skills: " . count($allSkills));

    $results = [
        "synced_to_git" => [],
        "synced_to_clawhub" => [],
        "updated_git" => [],
        "updated_clawhub" => [],
        "no_change" => [],
        "errors" => []
    ];

    sort($allSkills);
    foreach ($allSkills as $skill) {
        try {
            $result = sync_skill_bidirectional($skill, $dryRun);
            $results[$result][] = $skill;
        } catch (Exception $e) {
            log("ERROR syncing {$skill}: " . $e->getMessage(), "ERROR");
            $results["errors"][] = $skill;
        }
    }

    // Zusammenfassung
    log("\n=== SYNC ZUSAMMENFASSUNG ===");
    log("Neu in Git: " . count($results['synced_to_git']) . " - " . json_encode($results['synced_to_git']));
    log("Neu in ClawHub: " . count($results['synced_to_clawhub']) . " - " . json_encode($results['synced_to_clawhub']));
    log("Git aktualisiert: " . count($results['updated_git']) . " - " . json_encode($results['updated_git']));
    log("ClawHub aktualisiert: " . count($results['updated_clawhub']) . " - " . json_encode($results['updated_clawhub']));
    log("Keine Änderung: " . count($results['no_change']));
    log("Fehler: " . count($results['errors']) . " - " . json_encode($results['errors']));

    // Ein Dry-Run bleibt vollständig nicht-mutierend (abgesehen vom Audit-Log).
    if (!$dryRun) {
        if (!isset($state["sync_history"])) {
            $state["sync_history"] = [];
        }
        $state["sync_history"][] = [
            "timestamp" => date('c'),
            "results" => $results
        ];
        // Nur letzte 100 Einträge behalten
        $state["sync_history"] = array_slice($state["sync_history"], -100);
        save_state($state);
    }

    log("=== Sync Agent beendet ===\n");
}

// Main execution
main();
