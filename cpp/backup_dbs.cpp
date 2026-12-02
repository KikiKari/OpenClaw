// abstraction-provenance: {"artifact_sha256": "8a36cd3e30dcb88c4c3aac043ddfb2eb78ec67e37931587d0418f3e1523689f9", "source_sha256": "2650544865ea01173e95c95ab46c2656bb0aba4302c38b2eee3c272f18ba937d", "target_language": "cpp"}
// backup_dbs.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway2:tmp/backup_dbs.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <filesystem>
#include <chrono>
#include <iomanip>
#include <sstream>
#include <string>
#include <vector>

namespace fs = std::filesystem;

int main() {
    // Get workspace path from environment variable or use default
    const char* workspace_env = std::getenv("OPENCLAW_WORKSPACE");
    std::string workspace = workspace_env ? workspace_env : "/workspace";
    
    // Create backup directory path
    fs::path backup_dir = fs::path(workspace) / "db" / "backups";
    
    // Ensure backup_dir exists
    fs::create_directories(backup_dir);
    
    // Generate timestamp
    auto now = std::chrono::system_clock::now();
    auto time_t = std::chrono::system_clock::to_time_t(now);
    std::stringstream ss;
    ss << std::put_time(std::localtime(&time_t), "%Y-%m-%d_%H-%M");
    std::string timestamp = ss.str();
    
    // Database names to backup
    std::vector<std::string> db_names = {"docs.db", "tree.db"};
    
    for (const auto& db_name : db_names) {
        fs::path src = fs::path(workspace) / db_name;
        if (fs::exists(src) && fs::is_regular_file(src)) {
            fs::path dest = backup_dir / (timestamp + "_" + db_name + ".bak");
            fs::copy_file(src, dest, fs::copy_options::update_existing);
            std::cout << "Backup created: " << dest << std::endl;
        } else {
            std::cout << "Source db not found: " << src << std::endl;
        }
    }
    
    return 0;
}
