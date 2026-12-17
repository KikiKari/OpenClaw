// abstraction-provenance: {"artifact_sha256": "e419d3e3a9794bcd7edffdbb643f137828c8755d77723caa30c4b8d891a16e57", "source_sha256": "13d3188a43593fc462e34986e11913f715c38d3ec54128b71ba71024d5419be6", "target_language": "cpp"}
// run.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/docker/cleanup-smoke/run.sh
// Erzeugt: 2026-12-17 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <filesystem>
#include <string>
#include <cstdlib>
#include <sys/wait.h>
#include <unistd.h>

namespace fs = std::filesystem;

int main() {
    // Set up environment variables
    const std::string OPENCLAW_STATE_DIR = "/tmp/openclaw-test";
    const std::string OPENCLAW_CONFIG_PATH = OPENCLAW_STATE_DIR + "/openclaw.json";

    std::cout << "==> Build" << std::endl;
    
    // Run pnpm build
    int status = system("pnpm build >/tmp/openclaw-cleanup-build.log 2>&1");
    if (status != 0) {
        std::cout << "Build failed" << std::endl;
        return 1;
    }

    std::cout << "==> Seed state" << std::endl;
    
    // Create directories
    fs::create_directories(OPENCLAW_STATE_DIR + "/credentials");
    fs::create_directories(OPENCLAW_STATE_DIR + "/agents/main/sessions");
    
    // Create config file
    std::ofstream config_file(OPENCLAW_CONFIG_PATH);
    config_file << "{}" << std::endl;
    config_file.close();
    
    // Create marker file
    std::ofstream marker_file(OPENCLAW_STATE_DIR + "/credentials/marker.txt");
    marker_file << "creds" << std::endl;
    marker_file.close();
    
    // Create sessions file
    std::ofstream sessions_file(OPENCLAW_STATE_DIR + "/agents/main/sessions/sessions.json");
    sessions_file << "session" << std::endl;
    sessions_file.close();

    std::cout << "==> Reset (config+creds+sessions)" << std::endl;
    
    // Run pnpm reset
    status = system("pnpm openclaw reset --scope config+creds+sessions --yes --non-interactive >/tmp/openclaw-cleanup-reset.log 2>&1");
    if (status != 0) {
        std::cout << "Reset failed" << std::endl;
        return 1;
    }
    
    // Verify cleanup
    if (fs::exists(OPENCLAW_CONFIG_PATH)) {
        std::cout << "Config still exists" << std::endl;
        return 1;
    }
    if (fs::exists(OPENCLAW_STATE_DIR + "/credentials")) {
        std::cout << "Credentials still exist" << std::endl;
        return 1;
    }
    if (fs::exists(OPENCLAW_STATE_DIR + "/agents/main/sessions")) {
        std::cout << "Sessions still exist" << std::endl;
        return 1;
    }

    std::cout << "==> Recreate minimal config" << std::endl;
    
    // Create directories again
    fs::create_directories(OPENCLAW_STATE_DIR + "/credentials");
    
    // Create config file
    std::ofstream config_file2(OPENCLAW_CONFIG_PATH);
    config_file2 << "{}" << std::endl;
    config_file2.close();

    std::cout << "==> Uninstall (state only)" << std::endl;
    
    // Run pnpm uninstall
    status = system("pnpm openclaw uninstall --state --yes --non-interactive >/tmp/openclaw-cleanup-uninstall.log 2>&1");
    if (status != 0) {
        std::cout << "Uninstall failed" << std::endl;
        return 1;
    }
    
    // Verify cleanup
    if (fs::exists(OPENCLAW_STATE_DIR)) {
        std::cout << "State still exists" << std::endl;
        return 1;
    }

    std::cout << "OK" << std::endl;
    
    return 0;
}
