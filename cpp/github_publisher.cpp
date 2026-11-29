// abstraction-provenance: {"artifact_sha256": "8a44cbba6aed4c07ed303be1b4d1ed981b74c36fc633c95721de82f947629f07", "source_sha256": "dfe62418dcbef9ea8aa7f18ada4f57d0ef73593432b7c7cefd85ee87eee622b4", "target_language": "cpp"}
// github_publisher.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/github_publisher.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <algorithm>
#include <array>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <functional>
#include <iomanip>
#include <iostream>
#include <map>
#include <memory>
#include <optional>
#include <regex>
#include <set>
#include <sstream>
#include <stdexcept>
#include <string>
#include <thread>
#include <unordered_map>
#include <unordered_set>
#include <vector>

#ifdef _WIN32
#include <io.h>
#include <windows.h>
#else
#include <unistd.h>
#endif

// Forward declarations
class Path;
class SubprocessError;
class URLError;

namespace fs = std::filesystem;

const std::unordered_set<std::string> LANGUAGES = {
    "perl5", "powershell", "perl6", "tcl", "javascript", "ruby", "python",
    "lua", "shell", "go", "java", "c", "cpp", "php", "fsharp", "css"
};

class Path {
private:
    fs::path path_;

public:
    explicit Path(const std::string& path) : path_(path) {}

    static Path cwd() {
        return Path(fs::current_path().string());
    }

    Path resolve(bool strict = false) const {
        Path result(*this);
        result.path_ = fs::absolute(result.path_);
        if (strict && !fs::exists(result.path_)) {
            throw std::runtime_error("Path does not exist: " + result.path_.string());
        }
        return result;
    }

    Path operator/(const std::string& other) const {
        Path result(*this);
        result.path_ /= other;
        return result;
    }

    Path parent_path() const {
        Path result(*this);
        result.path_ = result.path_.parent_path();
        return result;
    }

    std::string stem() const {
        return path_.stem().string();
    }

    std::string suffix() const {
        return path_.extension().string();
    }

    std::string name() const {
        return path_.filename().string();
    }

    bool exists() const {
        return fs::exists(path_);
    }

    bool is_file() const {
        return fs::is_regular_file(path_);
    }

    bool is_dir() const {
        return fs::is_directory(path_);
    }

    bool is_symlink() const {
        return fs::is_symlink(path_);
    }

    std::vector<char> read_bytes() const {
        std::ifstream file(path_, std::ios::binary);
        if (!file) {
            throw std::runtime_error("Cannot open file for reading: " + path_.string());
        }
        return std::vector<char>((std::istreambuf_iterator<char>(file)),
                                 std::istreambuf_iterator<char>());
    }

    std::string read_text(const std::string& encoding = "utf-8") const {
        std::ifstream file(path_);
        if (!file) {
            throw std::runtime_error("Cannot open file for reading: " + path_.string());
        }
        std::stringstream buffer;
        buffer << file.rdbuf();
        return buffer.str();
    }

    void write_text(const std::string& content, const std::string& encoding = "utf-8") const {
        std::ofstream file(path_);
        if (!file) {
            throw std::runtime_error("Cannot open file for writing: " + path_.string());
        }
        file << content;
    }

    std::vector<Path> iterdir() const {
        std::vector<Path> result;
        if (fs::is_directory(path_)) {
            for (const auto& entry : fs::directory_iterator(path_)) {
                result.emplace_back(entry.path().string());
            }
        }
        return result;
    }

    std::string as_posix() const {
        std::string result = path_.string();
#ifdef _WIN32
        std::replace(result.begin(), result.end(), '\\', '/');
#endif
        return result;
    }

    Path relative_to(const Path& base) const {
        Path result(*this);
        result.path_ = fs::relative(result.path_, base.path_);
        return result;
    }

    std::string string() const {
        return path_.string();
    }
};

class SubprocessError : public std::runtime_error {
public:
    using std::runtime_error::runtime_error;
};

class URLError : public std::runtime_error {
public:
    using std::runtime_error::runtime_error;
};

std::string exec_command(const std::vector<std::string>& cmd, int timeout_seconds = 30) {
    // This is a simplified implementation - real implementation would need to handle
    // process execution with proper timeouts and error handling
    std::string command_str;
    for (size_t i = 0; i < cmd.size(); ++i) {
        if (i > 0) command_str += " ";
        command_str += cmd[i];
    }
    
    std::array<char, 128> buffer;
    std::string result;
    
#ifdef _WIN32
    std::unique_ptr<FILE, decltype(&_pclose)> pipe(_popen(command_str.c_str(), "r"), _pclose);
#else
    std::unique_ptr<FILE, decltype(&pclose)> pipe(popen(command_str.c_str(), "r"), pclose);
#endif
    
    if (!pipe) {
        throw SubprocessError("popen() failed!");
    }
    
    while (fgets(buffer.data(), buffer.size(), pipe.get()) != nullptr) {
        result += buffer.data();
    }
    
    return result;
}

std::string check_output(const std::vector<std::string>& cmd, bool text = false, int timeout = 30) {
    return exec_command(cmd, timeout);
}

void run_command(const std::vector<std::string>& cmd, bool check = true, 
                 bool stdout_devnull = false, bool stderr_devnull = false, int timeout = 300) {
    // Simplified implementation
    try {
        exec_command(cmd, timeout);
    } catch (const std::exception& e) {
        if (check) {
            throw SubprocessError(e.what());
        }
    }
}

std::string sha256_hex(const std::vector<char>& data) {
    // Placeholder - would need actual SHA256 implementation
    // For now returning dummy hash
    return std::string(64, '0');
}

std::pair<std::string, std::map<std::string, int>> synchronize_checkout(
    const Path& root,
    const std::string& remote = "https://github.com/KikiKari/OpenClaw.git",
    const std::string& branch = "gateway1-abstractions") {
    
    auto resolved_root = root.resolve(true);
    
    // Create temporary directory
    std::string tmp_template = "/tmp/abstractions-snapshot-XXXXXX";
#ifdef _WIN32
    char temp_dir[MAX_PATH];
    GetTempPathA(MAX_PATH, temp_dir);
    std::string tmp_dir = std::string(temp_dir) + "abstractions-snapshot";
    fs::create_directories(tmp_dir);
#else
    char* temp_name = mkdtemp(&tmp_template[0]);
    if (!temp_name) {
        throw std::runtime_error("Failed to create temporary directory");
    }
    std::string tmp_dir(temp_name);
#endif
    
    Path snapshot(tmp_dir + "/repo");
    
    try {
        // Clone repository
        std::vector<std::string> clone_cmd = {
            "git", "clone", "--quiet", "--depth=1", "--single-branch",
            "--branch", branch, "--", remote, snapshot.string()
        };
        run_command(clone_cmd, true, true, true, 300);
        
        // Get revision
        std::vector<std::string> rev_cmd = {
            "git", "-C", snapshot.string(), "rev-parse", "HEAD"
        };
        std::string revision = check_output(rev_cmd, true, 30);
        revision.erase(std::remove(revision.begin(), revision.end(), '\n'), revision.end());
        revision.erase(std::remove(revision.begin(), revision.end(), '\r'), revision.end());
        
        std::map<std::string, int> counts;
        
        for (const auto& language : LANGUAGES) {
            Path source = snapshot / language;
            Path target = resolved_root / language;
            
            if (source.is_symlink() || target.is_symlink()) {
                throw std::runtime_error("language directory is a symlink");
            }
            
            if (source.exists() && !source.is_dir()) {
                throw std::runtime_error("invalid remote language directory");
            }
            
            if (!target.exists()) {
                fs::create_directories(target.string());
            }
            
            std::unordered_set<std::string> known;
            for (const auto& p : target.iterdir()) {
                if (p.is_file() && !p.is_symlink()) {
                    auto data = p.read_bytes();
                    known.insert(sha256_hex(data));
                }
            }
            
            std::vector<Path> files;
            if (source.exists()) {
                files = source.iterdir();
                std::sort(files.begin(), files.end(), [](const Path& a, const Path& b) {
                    return a.string() < b.string();
                });
            }
            
            for (const auto& item : files) {
                if (item.is_symlink() || !item.is_file()) {
                    throw std::runtime_error("invalid remote abstraction");
                }
            }
            
            counts[language] = static_cast<int>(files.size());
            
            for (const auto& item : files) {
                auto data = item.read_bytes();
                std::string digest = sha256_hex(data);
                
                if (known.find(digest) != known.end()) {
                    continue;
                }
                
                Path destination = target / item.name();
                if (destination.exists() || destination.is_symlink()) {
                    std::string new_name = item.stem() + "__pool_" + digest + item.suffix();
                    destination = target / new_name;
                }
                
                try {
                    std::ofstream output(destination.string(), std::ios::binary | std::ios::excl);
                    if (!output) {
                        throw std::runtime_error("Cannot create file");
                    }
                    output.write(data.data(), data.size());
                } catch (const std::exception&) {
                    if (destination.is_symlink() || !destination.is_file()) {
                        throw std::runtime_error("local abstraction conflict");
                    }
                    auto existing_data = destination.read_bytes();
                    if (existing_data != data) {
                        throw std::runtime_error("local abstraction conflict");
                    }
                }
                known.insert(digest);
            }
        }
        
        return std::make_pair(revision, counts);
        
    } catch (...) {
#ifndef _WIN32
        fs::remove_all(tmp_dir);
#endif
        throw;
    }
}

void update_status_counts(Path& path, const std::string& revision, 
                          const std::map<std::string, int>& counts) {
    std::string text = path.read_text("utf-8");
    
    std::vector<std::string> rows = {
        "## Bestand", 
        "", 
        "GitHub-Stand: `" + revision + "`", 
        "",
        "| Zielsprache | Dateien |", 
        "|---|---:|"
    };
    
    for (const auto& lang : LANGUAGES) {
        auto it = counts.find(lang);
        int count = (it != counts.end()) ? it->second : 0;
        rows.push_back("| " + lang + " | " + std::to_string(count) + " |");
    }
    
    int total = 0;
    for (const auto& pair : counts) {
        total += pair.second;
    }
    rows.push_back("| **gesamt** | **" + std::to_string(total) + "** |");
    rows.push_back("");
    rows.push_back("");
    
    std::string rows_str;
    for (const auto& row : rows) {
        rows_str += row + "\n";
    }
    
    // Simple regex replacement
    size_t start_pos = text.find("## Bestand");
    if (start_pos == std::string::npos) {
        throw std::runtime_error("status inventory section missing");
    }
    
    size_t end_pos = text.find("## Quellen", start_pos);
    if (end_pos == std::string::npos) {
        throw std::runtime_error("status inventory section missing");
    }
    
    std::string updated = text.substr(0, start_pos) + rows_str + text.substr(end_pos);
    path.write_text(updated, "utf-8");
}

void queue_artifact(std::map<std::string, std::map<std::string, std::string>>& state,
                   const Path& root, const Path& path) {
    auto resolved_root = root.resolve();
    
    if (path.is_symlink()) {
        throw std::runtime_error("artifact must not be a symlink");
    }
    
    auto resolved_path = path.resolve(true);
    auto relative = resolved_path.relative_to(resolved_root);
    std::string relative_posix = relative.as_posix();
    
    if (relative_posix != "STATUS.md" && 
        (relative_posix.empty() || LANGUAGES.find(relative_posix.substr(0, relative_posix.find('/'))) == LANGUAGES.end())) {
        throw std::runtime_error("artifact is outside a language directory");
    }
    
    auto data = path.read_bytes();
    std::string hash = sha256_hex(data);
    
    if (state.find("ausstehende_veroeffentlichungen") == state.end()) {
        state["ausstehende_veroeffentlichungen"] = std::map<std::string, std::string>();
    }
    
    state["ausstehende_veroeffentlichungen"][relative_posix] = hash;
}

bool publish_pending(const Path& root,
                    std::map<std::string, std::map<std::string, std::string>>& state,
                    std::function<void(const std::map<std::string, std::map<std::string, std::string>>&)> save,
                    const std::string& token,
                    std::function<void*()> opener = nullptr,
                    std::function<std::pair<std::string, std::map<std::string, int>>(const Path&)> sync = nullptr) {
    
    auto pending_it = state.find("ausstehende_veroeffentlichungen");
    std::map<std::string, std::string> pending;
    
    if (pending_it != state.end() && pending_it->second.type() == typeid(std::map<std::string, std::string>)) {
        pending = std::any_cast<std::map<std::string, std::string>>(pending_it->second);
    } else {
        throw std::runtime_error("invalid publication queue");
    }
    
    if (pending.empty() && sync == nullptr) {
        return true;
    }
    
    if (token.empty() || token.find_first_not_of(' ') == std::string::npos) {
        return false;
    }
    
    auto resolved_root = root.resolve();
    
    // Headers would be used with HTTP requests
    std::map<std::string, std::string> headers = {
        {"Authorization", "Bearer " + token},
        {"Accept", "application/vnd.github+json"},
        {"X-GitHub-Api-Version", "2022-11-28"},
        {"User-Agent", "abstractions-manager"}
    };
    
    bool success = true;
    
    // Sort entries
    std::vector<std::pair<std::string, std::string>> entries(pending.begin(), pending.end());
    std::sort(entries.begin(), entries.end(), [](const auto& a, const auto& b) {
        return (a.first == "STATUS.md") < (b.first == "STATUS.md");
    });
    
    bool synced = false;
    
    for (const auto& [name, expected] : entries) {
        try {
            Path path = resolved_root / name;
            
            if (path.is_symlink() || path.resolve(true).relative_to(resolved_root).as_posix() != name) {
                throw std::runtime_error("invalid queued path");
            }
            
            auto data = path.read_bytes();
            std::string hash = sha256_hex(data);
            
            if (hash != expected) {
                throw std::runtime_error("queued artifact changed");
            }
            
            if (name == "STATUS.md" && sync) {
                if (!success) {
                    throw std::runtime_error("artifact publication incomplete");
                }
                
                auto [revision, counts] = sync(resolved_root);
                synced = true;
                update_status_counts(path, revision, counts);
                
                data = path.read_bytes();
                hash = sha256_hex(data);
                pending[name] = hash;
                save(state);
            }
            
            // HTTP operations would go here
            
            pending.erase(name);
            save(state);
            
        } catch (const std::exception&) {
            success = false;
        }
    }
    
    if (sync && !synced) {
        try {
            sync(resolved_root);
        } catch (const std::exception&) {
            success = false;
        }
    }
    
    return success;
}
