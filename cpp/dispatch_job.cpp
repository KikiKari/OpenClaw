// abstraction-provenance: {"artifact_sha256": "089eee7a4c51a31ed893bbf88492e4f8d056b9d6bd9229ccf7bba17db2f4b55a", "source_sha256": "128b137e5c7d86f81ea7fdb61718540c70e4ed38de4430ae6a23a5739962c024", "target_language": "cpp"}
// dispatch_job.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway2:skills/multi-nodes-utils/scripts/dispatch_job.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <map>
#include <fstream>
#include <filesystem>
#include <cstdlib>
#include <sstream>
#include <algorithm>
#include <cstring>
#include <unistd.h>
#include <sys/wait.h>

namespace fs = std::filesystem;

// Node-Konfiguration
const std::map<std::string, std::map<std::string, std::string>> NODES = {
    {"node1", {{"always_available", "true"}, {"capacity", "medium"}, {"priority", "2"}}},
    {"node2", {{"always_available", "true"}, {"capacity", "medium"}, {"priority", "3"}}},
    {"node3", {{"always_available", "false"}, {"capacity", "medium"}, {"priority", "4"}}},
    {"node5", {{"always_available", "false"}, {"capacity", "low"}, {"priority", "5"}, {"device", "Redmi Note 11S"}}},
    {"node7", {{"always_available", "true"}, {"capacity", "high"}, {"priority", "1"}}}
};

class JobDispatcher {
public:
    // Bewertet Job-Gewicht basierend auf Skriptgröße und Anzahl der Ziele
    std::string get_job_weight(const fs::path& script_path, int target_langs_count = 1) {
        if (!fs::exists(script_path)) {
            return "medium";
        }

        auto script_size = fs::file_size(script_path);
        auto total_work = script_size * target_langs_count;

        if (total_work > 50000) {
            return "heavy";
        } else if (total_work > 10000) {
            return "medium";
        } else {
            return "light";
        }
    }

    // Wählt besten Node basierend auf Job-Gewicht
    std::string select_node(const std::string& job_weight) {
        std::vector<std::string> preferred;

        if (job_weight == "heavy") {
            preferred = {"node7", "node2", "node1"};
        } else if (job_weight == "medium") {
            preferred = {"node2", "node1", "node7"};
        } else {
            preferred = {"node5", "node1", "node2"};
        }

        for (const auto& node_id : preferred) {
            if (check_node_available(node_id)) {
                return node_id;
            }
        }

        return "node1";
    }

private:
    // Prüft ob Node erreichbar ist
    bool check_node_available(const std::string& node_id) {
        auto it = NODES.find(node_id);
        if (it == NODES.end()) {
            return false;
        }

        const auto& node = it->second;
        std::string always_available_str = node.at("always_available");
        bool always_available = (always_available_str == "true");

        if (!always_available) {
            if (node_id == "node5") {
                return _check_mobile_online();
            }
            return false;
        }

        // Für immer-verfügbare Nodes: prüfe ob wirklich online
        std::vector<std::string> cmd = {"openclaw", "nodes", "status", node_id};
        int result = run_command(cmd, 3);
        return result == 0;
    }

    // Prüft ob Redmi (Node 5) Internet hat
    bool _check_mobile_online() {
        std::vector<std::string> cmd = {"openclaw", "nodes", "status", "node5"};
        std::string output;
        int result = run_command_with_output(cmd, 5, output);

        if (result != 0) return false;

        std::string lower_output = output;
        std::transform(lower_output.begin(), lower_output.end(), lower_output.begin(), ::tolower);
        return lower_output.find("online") != std::string::npos;
    }

    // Führt ein Kommando aus und gibt den Exit-Code zurück (mit Timeout)
    int run_command(const std::vector<std::string>& args, int timeout_seconds) {
        pid_t pid = fork();
        if (pid == 0) {
            // Kind-Prozess
            std::vector<char*> c_args;
            for (const auto& arg : args) {
                c_args.push_back(const_cast<char*>(arg.c_str()));
            }
            c_args.push_back(nullptr);

            execvp(c_args[0], c_args.data());
            _exit(127); // Fehler beim Exec
        } else if (pid > 0) {
            // Eltern-Prozess
            int status;
            bool timed_out = false;
            for (int i = 0; i < timeout_seconds; ++i) {
                int result = waitpid(pid, &status, WNOHANG);
                if (result == pid) {
                    if (WIFEXITED(status)) {
                        return WEXITSTATUS(status);
                    } else {
                        return 1;
                    }
                }
                sleep(1);
            }
            // Timeout: Prozess killen
            kill(pid, SIGKILL);
            waitpid(pid, &status, 0);
            return 1;
        } else {
            return 1; // Fork fehlgeschlagen
        }
    }

    // Führt Kommando aus und sammelt Ausgabe
    int run_command_with_output(const std::vector<std::string>& args, int timeout_seconds, std::string& output) {
        int pipefd[2];
        if (pipe(pipefd) == -1) {
            return 1;
        }

        pid_t pid = fork();
        if (pid == 0) {
            // Kind: schließt Lese-Ende, leitet stdout um
            close(pipefd[0]);
            dup2(pipefd[1], STDOUT_FILENO);
            close(pipefd[1]);

            std::vector<char*> c_args;
            for (const auto& arg : args) {
                c_args.push_back(const_cast<char*>(arg.c_str()));
            }
            c_args.push_back(nullptr);

            execvp(c_args[0], c_args.data());
            _exit(127);
        } else if (pid > 0) {
            // Eltern: schließt Schreib-Ende
            close(pipefd[1]);
            char buffer[1024];
            ssize_t count;
            std::ostringstream oss;

            bool timed_out = false;
            for (int i = 0; i < timeout_seconds; ++i) {
                fd_set read_fds;
                FD_ZERO(&read_fds);
                FD_SET(pipefd[0], &read_fds);

                struct timeval tv;
                tv.tv_sec = 1;
                tv.tv_usec = 0;

                int result = select(pipefd[0] + 1, &read_fds, nullptr, nullptr, &tv);
                if (result > 0) {
                    count = read(pipefd[0], buffer, sizeof(buffer));
                    if (count > 0) {
                        oss.write(buffer, count);
                    }
                }

                int status;
                if (waitpid(pid, &status, WNOHANG) == pid) {
                    if (WIFEXITED(status)) {
                        output = oss.str();
                        close(pipefd[0]);
                        return WEXITSTATUS(status);
                    } else {
                        close(pipefd[0]);
                        return 1;
                    }
                }
            }

            // Timeout
            kill(pid, SIGKILL);
            waitpid(pid, nullptr, 0);
            close(pipefd[0]);
            return 1;
        } else {
            close(pipefd[0]);
            close(pipefd[1]);
            return 1;
        }
    }
};

// Hilfsfunktion: split string by delimiter
std::vector<std::string> split(const std::string& s, char delimiter) {
    std::vector<std::string> tokens;
    std::string token;
    std::istringstream tokenStream(s);
    while (std::getline(tokenStream, token, delimiter)) {
        tokens.push_back(token);
    }
    return tokens;
}

// Hilfsfunktion: trim whitespace
std::string trim(const std::string& str) {
    size_t first = str.find_first_not_of(" \t\n\r");
    if (first == std::string::npos) return "";
    size_t last = str.find_last_not_of(" \t\n\r");
    return str.substr(first, (last - first + 1));
}

int main(int argc, char* argv[]) {
    std::string job_path_str;
    std::string langs_str = "perl5";
    std::string forced_weight;
    bool execute = false;

    // Einfacher Argumentparser (keine externe Bibliothek)
    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "--job" || arg == "-j") {
            if (i + 1 >= argc) {
                std::cerr << "❌ Missing value for " << arg << std::endl;
                return 1;
            }
            job_path_str = argv[++i];
        } else if (arg == "--langs" || arg == "-l") {
            if (i + 1 >= argc) {
                std::cerr << "❌ Missing value for " << arg << std::endl;
                return 1;
            }
            langs_str = argv[++i];
        } else if (arg == "--weight" || arg == "-w") {
            if (i + 1 >= argc) {
                std::cerr << "❌ Missing value for " << arg << std::endl;
                return 1;
            }
            forced_weight = argv[++i];
            if (forced_weight != "light" && forced_weight != "medium" && forced_weight != "heavy") {
                std::cerr << "❌ Invalid weight. Must be light, medium, or heavy." << std::endl;
                return 1;
            }
        } else if (arg == "--execute" || arg == "-x") {
            execute = true;
        } else {
            std::cerr << "❌ Unknown argument: " << arg << std::endl;
            return 1;
        }
    }

    if (job_path_str.empty()) {
        std::cerr << "❌ Required argument --job is missing." << std::endl;
        return 1;
    }

    fs::path job_path(job_path_str);
    if (!fs::exists(job_path)) {
        std::cerr << "❌ Job not found: " << job_path_str << std::endl;
        return 1;
    }

    JobDispatcher dispatcher;
    auto target_langs = split(langs_str, ',');
    for (auto& lang : target_langs) {
        lang = trim(lang);
    }

    std::string weight;
    if (!forced_weight.empty()) {
        weight = forced_weight;
    } else {
        weight = dispatcher.get_job_weight(job_path, static_cast<int>(target_langs.size()));
    }

    std::string selected_node = dispatcher.select_node(weight);

    // Ausgabe
    std::cout << "📦 Job Dispatch Information" << std::endl;
    std::cout << std::string(50, '=') << std::endl;
    std::cout << "Job: " << job_path_str << std::endl;
    std::cout << "Size: " << fs::file_size(job_path) << " bytes" << std::endl;

    std::ostringstream langs_oss;
    for (size_t i = 0; i < target_langs.size(); ++i) {
        if (i > 0) langs_oss << ", ";
        langs_oss << target_langs[i];
    }
    std::cout << "Target langs: " << langs_oss.str() << std::endl;
    std::cout << "Job weight: " << weight << std::endl;
    std::cout << "Selected node: " << selected_node << std::endl;
    std::cout << std::string(50, '=') << std::endl;

    if (execute) {
        std::cout << "\n🚀 Executing on " << selected_node << "..." << std::endl;
        std::cout << "(Remote execution not yet implemented)" << std::endl;
    } else {
        std::cout << "\n💡 To execute: " << argv[0] << " --job " << job_path_str << " --execute" << std::endl;
    }

    return 0;
}
