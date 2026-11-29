// abstraction-provenance: {"artifact_sha256": "948586e9c179e2c35064ce12b664479a998406f948c8bde9c822e98e441781e1", "source_sha256": "a77f5c2629fe7fafac268cfbf2f0b3e77a194322aee8f9c06967eb6c33db043e", "target_language": "cpp"}
// openclaw-maintenance.sh — portiert nach cpp
// Quelle: shell, OpenClaw@gateway2:scripts/openclaw-maintenance.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <cstdlib>
#include <iostream>
#include <string>
#include <vector>
#include <filesystem>
#include <stdexcept>

namespace fs = std::filesystem;

void executeCommand(const std::string& command) {
    int result = std::system(command.c_str());
    if (result != 0) {
        throw std::runtime_error("Command failed: " + command);
    }
}

int main() {
    try {
        // Bestimme den Pfad zur OpenClaw-Binärdatei
        const char* openclaw_bin_env = std::getenv("OPENCLAW_BIN");
        std::string OPENCLAW_BIN = openclaw_bin_env ? openclaw_bin_env : 
            (std::string(std::getenv("HOME")) + "/.local/bin/openclaw");

        // Prüfe, ob die Binärdatei existiert und ausführbar ist
        if (!fs::exists(OPENCLAW_BIN) || !fs::is_regular_file(OPENCLAW_BIN)) {
            std::cerr << "ERROR: OpenClaw binary not found: " << OPENCLAW_BIN << std::endl;
            return 1;
        }

        std::cout << "Using OpenClaw: " << executeCommand(OPENCLAW_BIN + " --version") << std::endl;

        // === 1. Service-/Config-Drift ===
        executeCommand(OPENCLAW_BIN + " doctor");

        // === 2. Plugin-Stage (Registry refresh only; updates are explicit/manual) ===
        executeCommand(OPENCLAW_BIN + " plugins registry --refresh");
        
        const char* run_plugin_update = std::getenv("RUN_PLUGIN_UPDATE");
        if (run_plugin_update && std::string(run_plugin_update) == "1") {
            executeCommand(OPENCLAW_BIN + " plugins update --all");
        } else {
            std::cout << "Skipping plugin update. Run with RUN_PLUGIN_UPDATE=1 to enable." << std::endl;
        }

        // === 3. Tasks ===
        executeCommand(OPENCLAW_BIN + " tasks maintenance --apply");

        // === 4. Sessions – alle Agents auf einmal ===
        executeCommand(OPENCLAW_BIN + " sessions cleanup --enforce --all-agents");

        // === 5. Memory – status/index decken alle Agents ab ===
        executeCommand(OPENCLAW_BIN + " memory status --deep --fix");
        executeCommand(OPENCLAW_BIN + " memory index --force");

        // === 6. Memory promote – MUSS pro Agent ===
        std::vector<std::string> agents = {"main", "knecht", "docs", "ops-hub", "cron"};
        for (const auto& agent : agents) {
            executeCommand(OPENCLAW_BIN + " memory promote --apply --agent " + agent);
        }

        // === 7. Secrets ===
        executeCommand(OPENCLAW_BIN + " secrets reload");

    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }

    return 0;
}
