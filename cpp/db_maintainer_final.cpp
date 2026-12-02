// abstraction-provenance: {"artifact_sha256": "5f74fa5ee4acb57638175d6930b3c22f199b53a856bf8b34cb01d064b55e6a61", "source_sha256": "6db6d29544c9f6ba2c699e0f701d325fb862911d31b819ea78a680f461efe86a", "target_language": "cpp"}
// db_maintainer_final.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_final.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <filesystem>
#include <string>
#include <chrono>
#include <iomanip>
#include <ctime>
#include <vector>
#include <array>
#include <cstdlib>
#include <cstring>
#include <sstream>
#include <stdexcept>
#include <algorithm>

namespace fs = std::filesystem;

// Simple logger to stdout
void log(const std::string& level, const std::string& msg) {
    auto now = std::chrono::system_clock::now();
    auto time_t_now = std::chrono::system_clock::to_time_t(now);
    std::tm tm_now;
    #ifdef _WIN32
        localtime_s(&tm_now, &time_t_now);
    #else
        localtime_r(&time_t_now, &tm_now);
    #endif
    std::ostringstream oss;
    oss << std::put_time(&tm_now, "%Y-%m-%d %H:%M:%S");
    std::cout << "[" << oss.str() << "] [" << level << "] " << msg << std::endl;
}

// Run a command and capture stdout
std::string run_command(const std::vector<std::string>& args, int timeout_seconds = 60) {
    #ifdef _WIN32
        // Windows implementation using _popen
        std::string cmd;
        for (const auto& arg : args) {
            if (!cmd.empty()) cmd += " ";
            cmd += arg;
        }
        FILE* pipe = _popen(cmd.c_str(), "r");
        if (!pipe) {
            log("ERROR", "Failed to open pipe for command");
            return "";
        }
        std::string result;
        char buffer[256];
        while (fgets(buffer, sizeof(buffer), pipe) != nullptr) {
            result += buffer;
        }
        int ret = _pclose(pipe);
        if (ret == -1) {
            log("ERROR", "Failed to close pipe");
            return "";
        }
        return result;
    #else
        // Unix-like implementation using popen
        std::string cmd;
        for (const auto& arg : args) {
            if (!cmd.empty()) cmd += " ";
            cmd += arg;
        }
        FILE* pipe = popen(cmd.c_str(), "r");
        if (!pipe) {
            log("ERROR", "Failed to open pipe for command");
            return "";
        }
        std::string result;
        char buffer[256];
        while (fgets(buffer, sizeof(buffer), pipe) != nullptr) {
            result += buffer;
        }
        int ret = pclose(pipe);
        if (ret == -1) {
            log("ERROR", "Failed to close pipe");
            return "";
        }
        return result;
    #endif
}

// Run a Python script with environment variable
int run_python_script(const fs::path& script_path, const std::string& workspace_path) {
    std::vector<std::string> args = {"python3", script_path.string()};
    std::string env_str = "OPENCLAW_WORKSPACE=" + workspace_path;
    
    #ifdef _WIN32
        // Windows: use _putenv_s
        _putenv_s("OPENCLAW_WORKSPACE", workspace_path.c_str());
        std::string cmd;
        for (const auto& arg : args) {
            if (!cmd.empty()) cmd += " ";
            cmd += arg;
        }
        FILE* pipe = _popen(cmd.c_str(), "r");
        if (!pipe) {
            log("ERROR", "Failed to open pipe for Python script");
            return -1;
        }
        char buffer[256];
        while (fgets(buffer, sizeof(buffer), pipe) != nullptr) {
            std::cout << buffer;
        }
        int ret = _pclose(pipe);
        #ifdef _MSC_VER
            return ret;
        #else
            return WEXITSTATUS(ret);
        #endif
    #else
        // Unix-like: use setenv and execvp (simpler: use system with env)
        setenv("OPENCLAW_WORKSPACE", workspace_path.c_str(), 1);
        std::string cmd;
        for (const auto& arg : args) {
            if (!cmd.empty()) cmd += " ";
            cmd += arg;
        }
        int ret = system(cmd.c_str());
        return WEXITSTATUS(ret);
    #endif
}

// Copy file
void copy_file(const fs::path& src, const fs::path& dest) {
    try {
        fs::copy_file(src, dest, fs::copy_options::overwrite_existing);
    } catch (const std::exception& e) {
        log("ERROR", "Failed to copy file: " + std::string(e.what()));
    }
}

// Format time point as string YYYY-MM-DD_HH-MM
std::string format_timestamp(const std::chrono::system_clock::time_point& tp) {
    auto time_t_now = std::chrono::system_clock::to_time_t(tp);
    std::tm tm_now;
    #ifdef _WIN32
        localtime_s(&tm_now, &time_t_now);
    #else
        localtime_r(&time_t_now, &tm_now);
    #endif
    std::ostringstream oss;
    oss << std::put_time(&tm_now, "%Y-%m-%d_%H-%M");
    return oss.str();
}

// Parse timestamp from backup filename
std::chrono::system_clock::time_point parse_backup_timestamp(const std::string& filename) {
    try {
        // Extract date and time parts: YYYY-MM-DD_HH-MM_dbname.bak
        size_t first_underscore = filename.find('_');
        if (first_underscore == std::string::npos || first_underscore < 10) {
            throw std::runtime_error("Invalid filename format");
        }
        std::string date_part = filename.substr(0, 10); // YYYY-MM-DD
        size_t second_underscore = filename.find('_', 11);
        if (second_underscore == std::string::npos || second_underscore <= 11) {
            throw std::runtime_error("Invalid filename format");
        }
        std::string time_part = filename.substr(11, second_underscore - 11); // HH-MM
        
        std::string dt_str = date_part + "_" + time_part;
        std::tm tm = {};
        std::istringstream ss(dt_str);
        ss >> std::get_time(&tm, "%Y-%m-%d_%H-%M");
        if (ss.fail()) {
            throw std::runtime_error("Failed to parse time");
        }
        return std::chrono::system_clock::from_time_t(std::mktime(&tm));
    } catch (...) {
        return std::chrono::system_clock::time_point{}; // invalid
    }
}

int main() {
    // Define workspace paths
    fs::path WORKSPACE = "/workspace";
    fs::path DB_DIR = WORKSPACE / "db";
    fs::path BACKUP_DIR = DB_DIR / "backups";
    fs::path LOG_DIR = WORKSPACE / "logs" / "db-maintainer";
    fs::path IMPORTANT_DIR = WORKSPACE / "important";

    // Ensure directories exist
    for (const auto& p : {DB_DIR, BACKUP_DIR, LOG_DIR, IMPORTANT_DIR}) {
        try {
            fs::create_directories(p);
        } catch (const std::exception& e) {
            log("ERROR", "Failed to create directory " + p.string() + ": " + std::string(e.what()));
        }
    }

    // Run tree command and update file
    std::vector<std::string> tree_args = {"tree", "-a", "-L", "8", WORKSPACE.string()};
    std::string tree_output = run_command(tree_args);
    if (tree_output.empty()) {
        log("ERROR", "tree command failed or returned empty output");
    } else {
        fs::path tree_file = IMPORTANT_DIR / "openclaw-tree.txt";
        auto now = std::chrono::system_clock::now();
        std::string timestamp = format_timestamp(now);
        std::string header = "# OpenClaw Workspace Tree\n# Generated: " + timestamp + "\n# Command: tree -a -L 8 " + WORKSPACE.string() + "\n# Auto-generated by db-maintainer\n\n";
        try {
            std::ofstream out(tree_file);
            if (!out) {
                log("ERROR", "Failed to open tree file for writing: " + tree_file.string());
            } else {
                out << header << tree_output;
                log("INFO", "Updated tree file at " + tree_file.string());
            }
        } catch (const std::exception& e) {
            log("ERROR", "Failed to write tree file: " + std::string(e.what()));
        }
    }

    // Run database update scripts
    fs::path update_docs_db = WORKSPACE / "scripts" / "update_docs_db.py";
    fs::path tree_indexer_v2 = WORKSPACE / "scripts" / "tree_indexer_v2.py";
    
    if (fs::exists(update_docs_db)) {
        int ret = run_python_script(update_docs_db, WORKSPACE.string());
        if (ret == 0) {
            log("INFO", "Successfully ran " + update_docs_db.filename().string());
        } else {
            log("ERROR", "Script " + update_docs_db.filename().string() + " failed with exit code " + std::to_string(ret));
        }
    } else {
        log("ERROR", "Script not found: " + update_docs_db.string());
    }
    
    if (fs::exists(tree_indexer_v2)) {
        int ret = run_python_script(tree_indexer_v2, WORKSPACE.string());
        if (ret == 0) {
            log("INFO", "Successfully ran " + tree_indexer_v2.filename().string());
        } else {
            log("ERROR", "Script " + tree_indexer_v2.filename().string() + " failed with exit code " + std::to_string(ret));
        }
    } else {
        log("ERROR", "Script not found: " + tree_indexer_v2.string());
    }

    // Create backups
    std::string timestamp = format_timestamp(std::chrono::system_clock::now());
    std::vector<std::string> db_names = {"docs.db", "tree.db"};
    for (const auto& db_name : db_names) {
        fs::path src = DB_DIR / db_name;
        if (fs::exists(src)) {
            fs::path dest = BACKUP_DIR / (timestamp + "_" + db_name + ".bak");
            try {
                copy_file(src, dest);
                log("INFO", "Backup created: " + dest.filename().string());
            } catch (const std::exception& e) {
                log("ERROR", "Failed to backup " + db_name + ": " + std::string(e.what()));
            }
        }
    }

    // Cleanup old backups (retention 3 days)
    auto now = std::chrono::system_clock::now();
    auto cutoff_time = std::chrono::system_clock::from_time_t(
        std::chrono::system_clock::to_time_t(now) - 3 * 24 * 60 * 60
    );
    
    try {
        for (const auto& entry : fs::directory_iterator(BACKUP_DIR)) {
            if (entry.is_regular_file()) {
                std::string filename = entry.path().filename().string();
                auto backup_time = parse_backup_timestamp(filename);
                if (backup_time != std::chrono::system_clock::time_point{}) {
                    if (backup_time < cutoff_time) {
                        try {
                            fs::remove(entry.path());
                            log("INFO", "Deleted old backup: " + filename);
                        } catch (const std::exception& e) {
                            log("ERROR", "Failed to delete backup " + filename + ": " + std::string(e.what()));
                        }
                    }
                }
            }
        }
    } catch (const std::exception& e) {
        log("ERROR", "Failed to iterate backup directory: " + std::string(e.what()));
    }

    log("INFO", "DB Maintainer cycle completed");
    return 0;
}
