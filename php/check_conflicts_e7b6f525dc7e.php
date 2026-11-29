<?php
// abstraction-provenance: {"artifact_sha256": "fcd6c5f3132cb1fe7017e54a43a3807a6918b422e265f3fe24717bd28d386413", "source_sha256": "5d90ebcd250a3cb80a0de664d94397af7ec03343d9d9fa64a28a9a11ad880754", "target_language": "php"}
// check_conflicts.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/sync-utils/scripts/check_conflicts.py
// auch in: OpenClaw@gateway2:skills/sync-utils/scripts/check_conflicts.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Check Conflicts - Erkennt Sync-Konflikte
 */

// Konstanten definieren
define('CLAWHUB_DIR', '/home/openclaw/.openclaw/workspace/skills');
define('GIT_DIR', '/home/openclaw/.openclaw/workspace/git/skills');

/**
 * Berechnet den Hash einer Datei
 * @param string $filepath Pfad zur Datei
 * @return string SHA256 Hash der Datei
 */
function get_file_hash($filepath) {
    if (!file_exists($filepath)) {
        return false;
    }
    return hash_file('sha256', $filepath);
}

/**
 * Prüft auf Konflikte zwischen ClawHub und Git
 */
function check_conflicts() {
    $conflicts = [];
    
    // Alle Skills die in beiden Orten existieren
    $common_skills = [];
    if (is_dir(CLAWHUB_DIR) && is_dir(GIT_DIR)) {
        $clawhub_skills = [];
        $clawhub_dirs = scandir(CLAWHUB_DIR);
        foreach ($clawhub_dirs as $dir) {
            if ($dir !== '.' && $dir !== '..' && is_dir(CLAWHUB_DIR . '/' . $dir)) {
                $clawhub_skills[] = $dir;
            }
        }
        
        $git_skills = [];
        $git_dirs = scandir(GIT_DIR);
        foreach ($git_dirs as $dir) {
            if ($dir !== '.' && $dir !== '..' && is_dir(GIT_DIR . '/' . $dir)) {
                $git_skills[] = $dir;
            }
        }
        
        $common_skills = array_intersect($clawhub_skills, $git_skills);
    }
    
    echo "Prüfe " . count($common_skills) . " Skills auf Konflikte...\n\n";
    
    foreach (array_values($common_skills) as $skill) {
        $clawhub_path = CLAWHUB_DIR . '/' . $skill;
        $git_path = GIT_DIR . '/' . $skill;
        
        // Alle Dateien vergleichen
        $skill_conflicts = [];
        
        // ClawHub Dateien
        $clawhub_files = [];
        $clawhub_iterator = new RecursiveIteratorIterator(
            new RecursiveDirectoryIterator($clawhub_path, RecursiveDirectoryIterator::SKIP_DOTS)
        );
        foreach ($clawhub_iterator as $file) {
            $filepath = $file->getPathname();
            if (strpos($filepath, '/.git/') === false && strpos($filepath, '\\.git\\') === false) {
                $rel_path = str_replace($clawhub_path . '/', '', $filepath);
                $clawhub_files[$rel_path] = $filepath;
            }
        }
        
        // Git Dateien
        $git_files = [];
        $git_iterator = new RecursiveIteratorIterator(
            new RecursiveDirectoryIterator($git_path, RecursiveDirectoryIterator::SKIP_DOTS)
        );
        foreach ($git_iterator as $file) {
            $filepath = $file->getPathname();
            if (strpos($filepath, '/.git/') === false && strpos($filepath, '\\.git\\') === false) {
                $rel_path = str_replace($git_path . '/', '', $filepath);
                $git_files[$rel_path] = $filepath;
            }
        }
        
        // Vergleiche gemeinsame Dateien
        $common_files = array_intersect_key($clawhub_files, $git_files);
        foreach ($common_files as $rel_path => $clawhub_filepath) {
            $git_filepath = $git_files[$rel_path];
            
            if (get_file_hash($clawhub_filepath) !== get_file_hash($git_filepath)) {
                $clawhub_mtime = date('Y-m-d H:i:s', filemtime($clawhub_filepath));
                $git_mtime = date('Y-m-d H:i:s', filemtime($git_filepath));
                
                $skill_conflicts[] = [
                    "file" => $rel_path,
                    "clawhub_modified" => $clawhub_mtime,
                    "git_modified" => $git_mtime,
                    "newer" => filemtime($clawhub_filepath) > filemtime($git_filepath) ? "clawhub" : "git"
                ];
            }
        }
        
        if (!empty($skill_conflicts)) {
            $conflicts[] = [
                "skill" => $skill,
                "conflicts" => $skill_conflicts
            ];
        }
    }
    
    // Ausgabe
    if (!empty($conflicts)) {
        echo "⚠️  KONFLIKTE GEFUNDEN:\n";
        echo str_repeat("=", 80) . "\n";
        
        foreach ($conflicts as $conflict) {
            echo "\n📦 Skill: " . $conflict['skill'] . "\n";
            echo str_repeat("-", 40) . "\n";
            
            foreach ($conflict['conflicts'] as $file_conflict) {
                echo "  📄 " . $file_conflict['file'] . "\n";
                echo "     ClawHub: " . $file_conflict['clawhub_modified'] . "\n";
                echo "     Git:     " . $file_conflict['git_modified'] . "\n";
                echo "     Neuer:   " . strtoupper($file_conflict['newer']) . "\n";
                echo "\n";
            }
        }
        
        echo str_repeat("=", 80) . "\n";
        echo "Gesamt: " . count($conflicts) . " Skills mit Konflikten\n";
        echo "\nNutze 'sync_utils/scripts/resolve_conflict.py' zum Auflösen.\n";
    } else {
        echo "✅ Keine Konflikte gefunden!\n";
        echo "Alle gemeinsamen Skills sind synchron.\n";
    }
}

/**
 * Hauptfunktion
 */
function main() {
    check_conflicts();
}

main();
?>
