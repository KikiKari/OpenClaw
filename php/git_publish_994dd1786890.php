<?php
// abstraction-provenance: {"artifact_sha256": "3b3f13aadb32f086da52369bcf8d81fd24dafc5986c265f25eea5ddbd05b8532", "source_sha256": "4c10c6b6fd911cb95da119f761f402073d1a836cab6b40a9f3b989536d5df5ec", "target_language": "php"}
// git_publish.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/git-publish-agent/scripts/git_publish.py
// auch in: OpenClaw@gateway2:skills/git-publish-agent/scripts/git_publish.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Git Publish Agent - Automatisierte Skill-Veröffentlichung
 */

$SKILLS_DIR = getenv('HOME') . '/.openclaw/workspace/skills';

function git_commit($skill_path, $message = null) {
    global $SKILLS_DIR;
    
    if (!$message) {
        $message = "[skill] Auto-update " . basename($skill_path) . " - " . date('c');
    }
    
    $parent_dir = dirname($SKILLS_DIR);
    
    exec("cd " . escapeshellarg($parent_dir) . " && git add " . escapeshellarg($skill_path), $output, $return_code);
    if ($return_code !== 0) {
        return false;
    }
    
    exec("cd " . escapeshellarg($parent_dir) . " && git commit -m " . escapeshellarg($message), $output, $return_code);
    return $return_code === 0;
}

function clawhub_publish($skill_name) {
    global $SKILLS_DIR;
    
    $skill_path = $SKILLS_DIR . '/' . $skill_name;
    $cmd = "clawhub publish " . escapeshellarg($skill_path) . 
           " --slug " . escapeshellarg($skill_name) . 
           " --version 1.0.0";
    
    exec($cmd, $output, $return_code);
    return [$return_code === 0, implode("\n", $output)];
}

function batch_publish() {
    global $SKILLS_DIR;
    
    // Check git status
    exec("git status --short " . escapeshellarg($SKILLS_DIR), $output, $return_code);
    
    $changed = [];
    foreach ($output as $line) {
        $line = trim($line);
        if ($line && strpos($line, 'skills/') !== false) {
            $parts = explode('skills/', $line);
            $skill_parts = explode('/', $parts[1]);
            $skill = $skill_parts[0];
            
            if (!in_array($skill, $changed)) {
                $changed[] = $skill;
            }
        }
    }
    
    echo "Changed skills: " . json_encode($changed) . "\n";
    
    // Publish with delay (simulated)
    $limit = min(5, count($changed));
    for ($i = 0; $i < $limit; $i++) {
        $skill = $changed[$i];
        
        if ($i > 0) {
            echo "Waiting 15min for rate limit...\n";
            // In real: sleep(900);
        }
        
        echo "Publishing $skill...\n";
        $commit_ok = git_commit($SKILLS_DIR . '/' . $skill);
        
        if ($commit_ok) {
            list($pub_ok, $output) = clawhub_publish($skill);
            echo "  " . ($pub_ok ? '✓' : '✗') . " $output\n";
        }
    }
}

function main() {
    global $argc, $argv, $SKILLS_DIR;
    
    $options = getopt('', ['skill:', 'all', 'no-publish', 'message:']);
    
    if (isset($options['skill'])) {
        $skill_path = $SKILLS_DIR . '/' . $options['skill'];
        
        if (isset($options['no-publish'])) {
            git_commit($skill_path, $options['message'] ?? null);
        } else {
            git_commit($skill_path, $options['message'] ?? null);
            clawhub_publish($options['skill']);
        }
    } elseif (isset($options['all'])) {
        batch_publish();
    } else {
        echo "Use --skill <name> or --all\n";
    }
}

main();
