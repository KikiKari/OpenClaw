<?php
// abstraction-provenance: {"artifact_sha256": "69273bc6695d618c72d95bc888259d114052aa560c6be85f60ceef92df03a808", "source_sha256": "8780fd3b730020944ddee0cfabb1d6dde324ba0be8de46b91510150d0b3f4e96", "target_language": "php"}
// sync_git_to_clawhub.py — portiert nach php
// Quelle: python, OpenClaw@gateway2:scripts/sync_git_to_clawhub.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
error_reporting(E_ALL & ~E_DEPRECATED);

$git_path = "/home/openclaw/.openclaw/workspace/git";
$git_repos = [
    "abstractions-utils",
    "sub-agents-utils", 
    "multi-nodes-utils",
    "Abstraktionen"
];

require_once '/home/openclaw/.openclaw/workspace/scripts/clawhub_sync_functions.php';

foreach ($git_repos as $repo) {
    $repo_path = str_replace("/", "/", $git_path . "/" . $repo);
    if (file_exists($repo_path)) {
        clawhub_log("Syncing {$repo} from Git to ClawHub...");
        if ($repo == "Abstraktionen") {
            continue; // Skip - ist kein Skill
        }
        clawhub_sync_to_clawhub($repo, false);
        clawhub_log("✅ {$repo} synced to ClawHub");
    }
}
?>
