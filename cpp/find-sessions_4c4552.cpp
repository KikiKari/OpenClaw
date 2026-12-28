// abstraction-provenance: {"artifact_sha256": "867ac286dbe488c4047433d49335e1305ef79dec8800f4d7b22b610eb54dfbfb", "source_sha256": "4c4552ce0adb2754080969f00b761c1c118766771e0595b8c9b416ee0842fbae", "target_language": "cpp"}
// find-sessions.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/skills/tmux/scripts/find-sessions.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <filesystem>
#include <algorithm>
#include <cstdlib>
#include <cstring>
#include <sstream>
#include <iomanip>

namespace fs = std::filesystem;

void print_usage() {
    std::cout << R"(
Usage: find-sessions [-L socket-name|-S socket-path|-A] [-q pattern]

List tmux sessions on a socket (default tmux socket if none provided).

Options:
  -L, --socket       tmux socket name (passed to tmux -L)
  -S, --socket-path  tmux socket path (passed to tmux -S)
  -A, --all          scan all sockets under OPENCLAW_TMUX_SOCKET_DIR
  -q, --query        case-insensitive substring to filter session names
  -h, --help         show this help
)";
}

std::string get_env(const std::string& name, const std::string& fallback) {
    const char* val = std::getenv(name.c_str());
    return val ? std::string(val) : fallback;
}

std::vector<std::string> split_string(const std::string& str, char delimiter) {
    std::vector<std::string> tokens;
    std::stringstream ss(str);
    std::string token;
    while (std::getline(ss, token, delimiter)) {
        tokens.push_back(token);
    }
    return tokens;
}

std::string to_lower(const std::string& str) {
    std::string result = str;
    std::transform(result.begin(), result.end(), result.begin(),
                   [](unsigned char c) { return std::tolower(c); });
    return result;
}

bool contains_case_insensitive(const std::string& haystack, const std::string& needle) {
    return to_lower(haystack).find(to_lower(needle)) != std::string::npos;
}

std::string execute_command(const std::vector<std::string>& args) {
    std::string command;
    for (const auto& arg : args) {
        if (!command.empty()) command += " ";
        command += "\"" + arg + "\"";
    }

    FILE* pipe = popen(command.c_str(), "r");
    if (!pipe) {
        return "";
    }

    std::string result;
    char buffer[256];
    while (fgets(buffer, sizeof(buffer), pipe) != nullptr) {
        result += buffer;
    }
    pclose(pipe);
    return result;
}

bool command_exists(const std::string& cmd) {
    std::string check_cmd = "which " + cmd;
    FILE* pipe = popen(check_cmd.c_str(), "r");
    if (!pipe) return false;
    char buffer[256];
    bool found = false;
    while (fgets(buffer, sizeof(buffer), pipe) != nullptr) {
        if (std::string(buffer).find(cmd) != std::string::npos) {
            found = true;
            break;
        }
    }
    pclose(pipe);
    return found;
}

void list_sessions(const std::string& label, const std::vector<std::string>& tmux_args, const std::string& query) {
    std::vector<std::string> cmd = {"tmux"};
    for (const auto& arg : tmux_args) {
        cmd.push_back(arg);
    }
    cmd.push_back("list-sessions");
    cmd.push_back("-F");
    cmd.push_back("#{session_name}\t#{session_attached}\t#{session_created_string}");

    std::string sessions_output = execute_command(cmd);
    if (sessions_output.empty()) {
        std::cerr << "No tmux server found on " << label << std::endl;
        throw std::runtime_error("No tmux server found");
    }

    if (!query.empty()) {
        std::istringstream iss(sessions_output);
        std::string line;
        std::string filtered;
        while (std::getline(iss, line)) {
            if (line.empty()) continue;
            if (contains_case_insensitive(line, query)) {
                filtered += line + "\n";
            }
        }
        sessions_output = filtered;
    }

    if (sessions_output.empty()) {
        std::cout << "No sessions found on " << label << std::endl;
        return;
    }

    std::cout << "Sessions on " << label << ":\n";
    std::istringstream iss(sessions_output);
    std::string line;
    while (std::getline(iss, line)) {
        if (line.empty()) continue;
        auto parts = split_string(line, '\t');
        if (parts.size() < 3) continue;

        std::string name = parts[0];
        std::string attached = parts[1];
        std::string created = parts[2];

        std::string attached_label = (attached == "1") ? "attached" : "detached";
        std::cout << "  - " << name << " (" << attached_label << ", started " << created << ")\n";
    }
}

int main(int argc, char* argv[]) {
    std::string socket_name;
    std::string socket_path;
    std::string query;
    bool scan_all = false;
    std::string socket_dir = get_env("OPENCLAW_TMUX_SOCKET_DIR", 
        get_env("TMPDIR", "/tmp") + "/openclaw-tmux-sockets");

    // Parse arguments
    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "-L" || arg == "--socket") {
            if (i + 1 >= argc) {
                std::cerr << "Missing argument for " << arg << std::endl;
                return 1;
            }
            socket_name = argv[++i];
        } else if (arg == "-S" || arg == "--socket-path") {
            if (i + 1 >= argc) {
                std::cerr << "Missing argument for " << arg << std::endl;
                return 1;
            }
            socket_path = argv[++i];
        } else if (arg == "-A" || arg == "--all") {
            scan_all = true;
        } else if (arg == "-q" || arg == "--query") {
            if (i + 1 >= argc) {
                std::cerr << "Missing argument for " << arg << std::endl;
                return 1;
            }
            query = argv[++i];
        } else if (arg == "-h" || arg == "--help") {
            print_usage();
            return 0;
        } else {
            std::cerr << "Unknown option: " << arg << std::endl;
            print_usage();
            return 1;
        }
    }

    // Validation
    if (scan_all && (!socket_name.empty() || !socket_path.empty())) {
        std::cerr << "Cannot combine --all with -L or -S" << std::endl;
        return 1;
    }

    if (!socket_name.empty() && !socket_path.empty()) {
        std::cerr << "Use either -L or -S, not both" << std::endl;
        return 1;
    }

    if (!command_exists("tmux")) {
        std::cerr << "tmux not found in PATH" << std::endl;
        return 1;
    }

    try {
        if (scan_all) {
            if (!fs::exists(socket_dir) || !fs::is_directory(socket_dir)) {
                std::cerr << "Socket directory not found: " << socket_dir << std::endl;
                return 1;
            }

            std::vector<std::string> sockets;
            for (const auto& entry : fs::directory_iterator(socket_dir)) {
                if (entry.is_regular_file() && entry.path().extension() == "") {
                    sockets.push_back(entry.path().string());
                }
            }

            if (sockets.empty()) {
                std::cerr << "No sockets found under " << socket_dir << std::endl;
                return 1;
            }

            int exit_code = 0;
            for (const auto& sock : sockets) {
                try {
                    list_sessions("socket path '" + sock + "'", {"-S", sock}, query);
                } catch (const std::exception& e) {
                    exit_code = 1;
                }
            }
            return exit_code;
        }

        std::vector<std::string> tmux_args;
        std::string socket_label = "default socket";

        if (!socket_name.empty()) {
            tmux_args.push_back("-L");
            tmux_args.push_back(socket_name);
            socket_label = "socket name '" + socket_name + "'";
        } else if (!socket_path.empty()) {
            tmux_args.push_back("-S");
            tmux_args.push_back(socket_path);
            socket_label = "socket path '" + socket_path + "'";
        }

        list_sessions(socket_label, tmux_args, query);
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }

    return 0;
}
