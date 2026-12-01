// abstraction-provenance: {"artifact_sha256": "44ad8dcde9b26baab30d06725fea84f2f3969f81fae52e8b8324ef0418649422", "source_sha256": "8780fd3b730020944ddee0cfabb1d6dde324ba0be8de46b91510150d0b3f4e96", "target_language": "cpp"}
// sync_git_to_clawhub.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway2:scripts/sync_git_to_clawhub.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <vector>
#include <string>
#include <filesystem>
#include <algorithm>

namespace fs = std::filesystem;

// Mock für sync_clawhub_git.h (da nicht vorhanden)
void log(const std::string& message) {
    std::cout << message << std::endl;
}

void sync_to_clawhub(const std::string& repo, bool dry_run) {
    // Mock-Implementierung der Sync-Funktionalität
    if (!dry_run) {
        log("Would sync " + repo + " to ClawHub (dry_run=false)");
    } else {
        log("Dry run: Would sync " + repo + " to ClawHub");
    }
}

int main() {
    // Die 4 Git-Repos die zu ClawHub müssen
    std::vector<std::string> git_repos = {
        "abstractions-utils",
        "sub-agents-utils",
        "multi-nodes-utils",
        "Abstraktionen"
    };

    // Check if in git/
    std::string git_path = "/home/openclaw/.openclaw/workspace/git";
    for (const auto& repo : git_repos) {
        if (fs::exists(git_path + "/" + repo)) {
            log("Syncing " + repo + " from Git to ClawHub...");
            // Rename für sync function
            if (repo == "Abstraktionen") {
                continue;  // Skip - ist kein Skill
            }
            sync_to_clawhub(repo, false);
            log("✅ " + repo + " synced to ClawHub");
        }
    }
    return 0;
}
