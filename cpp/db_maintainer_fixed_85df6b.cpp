// abstraction-provenance: {"artifact_sha256": "daaf59f958c3375ef3347bff54c297c58a11940e4380502e5aab9ff36dc5f154", "source_sha256": "85df6bc74a52c2dd1977cbff1fc1709e56dd7f91c0d7a8ca8ab566fe4e2759ca", "target_language": "cpp"}
// db_maintainer_fixed.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway2: .openclaw/tmp/db_maintainer_fixed.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <sstream>
#include <iomanip>
#include <filesystem>
#include <chrono>
#include <ctime>
#include <vector>
#include <map>
#include <string>
#include <algorithm>
#include <cstdlib>
#include <cstring>
#include <array>
#include <stdexcept>
#include <functional>
#include <memory>
#include <iomanip>

namespace fs = std::filesystem;

// Simple logger class
class Logger {
public:
    Logger() {
        auto now = std::chrono::system_clock::now();
        auto time_t_now = std::chrono::system_clock::to_time_t(now);
        std::tm tm_now;
        localtime_r(&time_t_now, &tm_now);
        std::ostringstream oss;
        oss << std::put_time(&tm_now, "%Y-%m-%d");
        std::string today = oss.str();
        log_dir_ = fs::path(std::getenv("OPENCLAW_WORKSPACE")) / "logs" / "db-maintainer";
        if (!fs::exists(log_dir_)) {
            fs::create_directories(log_dir_);
        }
        log_file_ = log_dir_ / (today + ".log");
    }

    void log(const std::string& level, const std::string& message) {
        auto now = std::chrono::system_clock::now();
        auto time_t_now = std::chrono::system_clock::to_time_t(now);
        std::tm tm_now;
        localtime_r(&time_t_now, &tm_now);
        std::ostringstream oss;
        oss << std::put_time(&tm_now, "%Y-%m-%d %H:%M:%S");
        std::string timestamp = oss.str();
        std::string line = "[" + timestamp + "] [" + level + "] " + message;
        std::cout << line << std::endl;
        std::ofstream file(log_file_, std::ios::app);
        if (file.is_open()) {
            file << line << '\n';
            file.close();
        }
    }

    void info(const std::string& msg) { log("INFO", msg); }
    void warn(const std::string& msg) { log("WARN", msg); }
    void error(const std::string& msg) { log("ERROR", msg); }

private:
    fs::path log_file_;
    fs::path log_dir_;
};

// Helper function to compute MD5 hash of a file
std::string compute_file_hash(const fs::path& filepath) {
    std::ifstream file(filepath, std::ios::binary);
    if (!file.is_open()) return "";

    std::array<unsigned char, 16> hash;
    MD5_CTX ctx;
    MD5_Init(&ctx);

    char buffer[8192];
    while (file.read(buffer, sizeof(buffer))) {
        MD5_Update(&ctx, buffer, file.gcount());
    }
    MD5_Update(&ctx, buffer, file.gcount());
    MD5_Final(hash.data(), &ctx);

    std::ostringstream oss;
    for (unsigned char c : hash) {
        oss << std::hex << std::setfill('0') << std::setw(2) << static_cast<int>(c);
    }
    return oss.str();
}

// JSON-like structure for state
struct MaintainerState {
    std::string last_check;
    std::string last_backup;
    std::string last_tree_update;
    std::map<std::string, std::string> file_hashes;

    void save(const fs::path& state_file) const {
        std::ofstream file(state_file);
        if (!file.is_open()) return;
        file << "{\n";
        file << "  \"last_check\": \"" << last_check << "\",\n";
        file << "  \"last_backup\": \"" << last_backup << "\",\n";
        file << "  \"last_tree_update\": \"" << last_tree_update << "\",\n";
        file << "  \"file_hashes\": {\n";
        bool first = true;
        for (const auto& [path, hash] : file_hashes) {
            if (!first) file << ",\n";
            first = false;
            file << "    \"" << path << "\": \"" << hash << "\"";
        }
        file << "\n  }\n";
        file << "}\n";
    }

    static MaintainerState load(const fs::path& state_file) {
        MaintainerState state;
        if (!fs::exists(state_file)) return state;

        std::ifstream file(state_file);
        if (!file.is_open()) return state;

        std::string content((std::istreambuf_iterator<char>(file)), std::istreambuf_iterator<char>());
        // Minimal JSON parsing for our specific structure
        // Extract file_hashes
        size_t hashes_start = content.find("\"file_hashes\": {");
        if (hashes_start != std::string::npos) {
            size_t hashes_end = content.find("}", hashes_start);
            std::string hashes_str = content.substr(hashes_start + 16, hashes_end - hashes_start - 16);
            size_t pos = 0;
            while ((pos = hashes_str.find("\"")) != std::string::npos) {
                size_t key_end = hashes_str.find("\"", pos + 1);
                if (key_end == std::string::npos) break;
                std::string key = hashes_str.substr(pos + 1, key_end - pos - 1);
                size_t colon_pos = hashes_str.find(":", key_end);
                if (colon_pos == std::string::npos) break;
                size_t val_start = hashes_str.find("\"", colon_pos + 1);
                if (val_start == std::string::npos) break;
                size_t val_end = hashes_str.find("\"", val_start + 1);
                if (val_end == std::string::npos) break;
                std::string value = hashes_str.substr(val_start + 1, val_end - val_start - 1);
                state.file_hashes[key] = value;
                hashes_str = hashes_str.substr(val_end + 1);
            }
        }

        // Extract other fields
        auto extract_str = [&](const std::string& key) -> std::string {
            size_t pos = content.find("\"" + key + "\": \"");
            if (pos == std::string::npos) return "";
            size_t start = pos + key.size() + 5;
            size_t end = content.find("\"", start);
            if (end == std::string::npos) return "";
            return content.substr(start, end - start);
        };

        state.last_check = extract_str("last_check");
        state.last_backup = extract_str("last_backup");
        state.last_tree_update = extract_str("last_tree_update");

        return state;
    }
};

// Helper function to run a command and capture output
std::string run_command(const std::vector<std::string>& args) {
    std::string command;
    for (const auto& arg : args) {
        if (!command.empty()) command += " ";
        command += arg;
    }

    FILE* pipe = popen(command.c_str(), "r");
    if (!pipe) return "";

    std::string result;
    char buffer[256];
    while (fgets(buffer, sizeof(buffer), pipe) != nullptr) {
        result += buffer;
    }
    pclose(pipe);
    // Remove trailing newline
    if (!result.empty() && result.back() == '\n') {
        result.pop_back();
    }
    return result;
}

// DatabaseMaintainer class
class DatabaseMaintainer {
public:
    DatabaseMaintainer() : logger_(), retention_days_(3) {
        // Set up paths
        const char* workspace_env = std::getenv("OPENCLAW_WORKSPACE");
        workspace_ = workspace_env ? fs::path(workspace_env) : fs::path("/workspace");
        db_dir_ = workspace_ / "db";
        backup_dir_ = db_dir_ / "backups";
        log_dir_ = workspace_ / "logs" / "db-maintainer";
        important_dir_ = workspace_ / "important";

        // Ensure directories exist
        fs::create_directories(backup_dir_);
        fs::create_directories(log_dir_);
        fs::create_directories(important_dir_);

        state_file_ = db_dir_ / "maintainer_state.json";
    }

    void run_cycle() {
        logger_.info("============================================================");
        logger_.info("DB Maintenance cycle start");
        logger_.info("============================================================");

        MaintainerState state = MaintainerState::load(state_file_);

        // Tree command and update file
        logger_.info("Running tree command (depth 6)...");
        std::string tree_output = run_tree_command();
        if (!tree_output.empty()) {
            update_tree_file(tree_output);
            state.last_tree_update = get_iso_timestamp();
        }

        // DB updates
        logger_.info("Updating docs.db and tree.db...");
        if (update_databases()) {
            logger_.info("Databases updated");
        }

        // Check for docs changes
        auto [changes, current_hashes] = check_for_changes();
        if (!changes.empty()) {
            logger_.info("Found " + std::to_string(changes.size()) + " docs changes");
            for (size_t i = 0; i < std::min(changes.size(), static_cast<size_t>(10)); ++i) {
                logger_.info(changes[i]);
            }
        }

        // Update state
        state.file_hashes = current_hashes;
        state.save(state_file_);
    }

private:
    Logger logger_;
    fs::path workspace_;
    fs::path db_dir_;
    fs::path backup_dir_;
    fs::path log_dir_;
    fs::path important_dir_;
    fs::path state_file_;
    int retention_days_;

    std::string get_iso_timestamp() {
        auto now = std::chrono::system_clock::now();
        auto time_t_now = std::chrono::system_clock::to_time_t(now);
        std::tm tm_now;
        localtime_r(&time_t_now, &tm_now);
        std::ostringstream oss;
        oss << std::put_time(&tm_now, "%Y-%m-%dT%H:%M:%S");
        return oss.str();
    }

    std::string run_tree_command() {
        // Try tree command first
        std::vector<std::string> tree_args = {"tree", "-a", "-L", "6", workspace_.string()};
        std::string output = run_command(tree_args);
        if (!output.empty()) {
            logger_.info("tree command succeeded");
            return output;
        }

        logger_.warn("tree command failed or binary not found, falling back to find");
        std::vector<std::string> find_args = {"find", workspace_.string(), "-maxdepth", "6", "-print"};
        output = run_command(find_args);
        if (!output.empty()) {
            logger_.info("fallback find command succeeded");
            return output;
        }

        logger_.error("fallback find command failed");
        return "";
    }

    bool update_tree_file(const std::string& tree_output) {
        if (tree_output.empty()) return false;

        fs::path tree_file = important_dir_ / "openclaw-tree.txt";
        std::ofstream file(tree_file);
        if (!file.is_open()) {
            logger_.error("Failed to write openclaw-tree.txt: cannot open file");
            return false;
        }

        auto now = std::chrono::system_clock::now();
        auto time_t_now = std::chrono::system_clock::to_time_t(now);
        std::tm tm_now;
        localtime_r(&time_t_now, &tm_now);
        std::ostringstream oss;
        oss << std::put_time(&tm_now, "%Y-%m-%dT%H:%M:%S");

        file << "# OpenClaw Workspace Tree\n";
        file << "# Generated: " << oss.str() << "\n";
        file << "# Command: tree -a -L 6 " << workspace_.string() << "\n";
        file << "# This file is auto-generated by db-maintainer\n\n";
        file << tree_output << "\n";
        file.close();

        logger_.info("openclaw-tree.txt updated: " + tree_file.string());
        return true;
    }

    std::vector<std::string> scan_documentations() {
        std::vector<std::string> docs;
        std::vector<std::string> patterns = {"*.md", "**/*.md"};
        for (const auto& pattern : patterns) {
            try {
                for (const auto& entry : fs::recursive_directory_iterator(workspace_)) {
                    if (entry.is_regular_file() && !entry.is_symlink()) {
                        std::string filename = entry.path().filename().string();
                        if (filename.size() >= 3 && filename.substr(filename.size() - 3) == ".md") {
                            std::string rel_path = fs::relative(entry.path(), workspace_).string();
                            if (rel_path.find("db/backups") != std::string::npos ||
                                rel_path.find("node_modules") != std::string::npos) {
                                continue;
                            }
                            docs.push_back(rel_path);
                        }
                    }
                }
            } catch (...) {
                // Ignore errors during globbing
            }
        }
        return docs;
    }

    std::pair<std::vector<std::string>, std::map<std::string, std::string>> check_for_changes() {
        MaintainerState state = MaintainerState::load(state_file_);
        std::vector<std::string> docs = scan_documentations();
        std::vector<std::string> changes;
        std::map<std::string, std::string> current_hashes;

        for (const auto& doc : docs) {
            fs::path doc_path = workspace_ / doc;
            std::string hash = compute_file_hash(doc_path);
            current_hashes[doc] = hash;

            if (state.file_hashes.find(doc) == state.file_hashes.end()) {
                changes.push_back("NEW: " + doc);
            } else if (state.file_hashes[doc] != hash) {
                changes.push_back("CHANGED: " + doc);
            }
        }

        for (const auto& [old_path, old_hash] : state.file_hashes) {
            if (current_hashes.find(old_path) == current_hashes.end()) {
                changes.push_back("DELETED: " + old_path);
            }
        }

        return {changes, current_hashes};
    }

    bool update_databases() {
        std::vector<fs::path> scripts = {
            workspace_ / "scripts" / "update_docs_db.py",
            workspace_ / "scripts" / "tree_indexer_v2.py"
        };

        for (const auto& script : scripts) {
            std::vector<std::string> args = {"python3", script.string()};
            std::string output = run_command(args);
            if (output.empty()) {
                logger_.error(script.filename().string() + " failed: no output");
                return false;
            }
            logger_.info(script.filename().string() + " succeeded");
        }

        return true;
    }

    void create_backup() {
        auto now = std::chrono::system_clock::now();
        auto time_t_now = std::chrono::system_clock::to_time_t(now);
        std::tm tm_now;
        localtime_r(&time_t_now, &tm_now);
        std::ostringstream oss;
        oss << std::put_time(&tm_now, "%Y-%m-%d_%H-%M");
        std::string timestamp = oss.str();

        std::vector<std::string> db_names = {"docs.db", "tree.db"};
        for (const auto& db_name : db_names) {
            fs::path source = db_dir_ / db_name;
            if (fs::exists(source)) {
                fs::path backup_path = backup_dir_ / (timestamp + "_" + db_name + ".bak");
                try {
                    fs::copy_file(source, backup_path, fs::copy_options::overwrite_existing);
                    logger_.info("Backup created: " + backup_path.filename().string());
                } catch (...) {
                    logger_.error("Failed to create backup for " + db_name);
                }
            }
        }
    }

    void cleanup_old_backups() {
        auto now = std::chrono::system_clock::now();
        auto cutoff_time = std::chrono::system_clock::to_time_t(
            std::chrono::system_clock::now() - std::chrono::days(retention_days_)
        );
        std::tm cutoff_tm;
        localtime_r(&cutoff_time, &cutoff_tm);

        int deleted = 0;
        std::vector<std::string> db_names = {"docs.db", "tree.db"};
        for (const auto& db_name : db_names) {
            for (const auto& entry : fs::directory_iterator(backup_dir_)) {
                if (entry.is_regular_file()) {
                    std::string filename = entry.path().filename().string();
                    if (filename.find(db_name + ".bak") == std::string::npos) continue;

                    // Parse date from filename: YYYY-MM-DD_HH-MM_docs.db.bak
                    size_t date_end = filename.find('_');
                    if (date_end == std::string::npos) continue;
                    std::string date_part = filename.substr(0, date_end);
                    size_t time_start = date_end + 1;
                    size_t time_end = filename.find('_', time_start);
                    if (time_end == std::string::npos) continue;
                    std::string time_part = filename.substr(time_start, time_end - time_start);

                    std::string datetime_str = date_part + "_" + time_part;
                    std::tm backup_tm = {};
                    std::istringstream iss(datetime_str);
                    iss >> std::get_time(&backup_tm, "%Y-%m-%d_%H-%M");
                    if (iss.fail()) {
                        logger_.warn("Could not parse backup date: " + filename);
                        continue;
                    }

                    std::time_t backup_time = std::mktime(&backup_tm);
                    if (backup_time < cutoff_time) {
                        try {
                            fs::remove(entry.path());
                            deleted++;
                            logger_.info("Deleted old backup: " + filename);
                        } catch (...) {
                            logger_.warn("Could not delete backup: " + filename);
                        }
                    }
                }
            }
        }

        if (deleted == 0) {
            logger_.info("No old backups to delete");
        } else {
            logger_.info("Deleted " + std::to_string(deleted) + " old backups (> " + std::to_string(retention_days_) + " days)");
        }
    }
};

// MD5 implementation (minimal, for file hashing)
#include <openssl/md5.h>

int main() {
    try {
        DatabaseMaintainer maintainer;
        maintainer.run_cycle();
    } catch (const std::exception& e) {
        std::cerr << "Fatal error: " << e.what() << std::endl;
        return 1;
    }
    return 0;
}
