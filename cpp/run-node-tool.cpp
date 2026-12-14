// abstraction-provenance: {"artifact_sha256": "ef98df49787d87a77ae390073327b5490fc90f50fab8c7a77e4d7f11e08bfb75", "source_sha256": "2e30e37c8dd05323768a506ca310c757e28b7cd03f08b931e92e71c5224d7e9a", "target_language": "cpp"}
// run-node-tool.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/pre-commit/run-node-tool.sh
// Erzeugt: 2026-12-14 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <filesystem>
#include <sstream>
#include <cstdlib>
#include <unistd.h>

std::string get_script_path(const char* argv0) {
    std::filesystem::path p(argv0);
    if (p.has_parent_path()) {
        return std::filesystem::absolute(p).string();
    } else {
        const char* path_env = std::getenv("PATH");
        if (path_env) {
            std::string path_str(path_env);
            std::stringstream ss(path_str);
            std::string dir;
            while (std::getline(ss, dir, ':')) {
                std::filesystem::path candidate = std::filesystem::path(dir) / p;
                if (std::filesystem::exists(candidate) && std::filesystem::is_regular_file(candidate)) {
                    if (access(candidate.c_str(), X_OK) == 0) {
                        return std::filesystem::absolute(candidate).string();
                    }
                }
            }
        }
        return std::filesystem::absolute(p).string();
    }
}

bool command_exists(const std::string& cmd) {
    const char* path_env = std::getenv("PATH");
    if (!path_env) return false;
    std::string path_str(path_env);
    std::stringstream ss(path_str);
    std::string dir;
    while (std::getline(ss, dir, ':')) {
        std::filesystem::path candidate = std::filesystem::path(dir) / cmd;
        if (std::filesystem::exists(candidate) && std::filesystem::is_regular_file(candidate)) {
            if (access(candidate.c_str(), X_OK) == 0) {
                return true;
            }
        }
    }
    return false;
}

void exec_command(const std::vector<std::string>& args) {
    std::vector<char*> argv;
    for (const auto& arg : args) {
        argv.push_back(const_cast<char*>(arg.c_str()));
    }
    argv.push_back(nullptr);
    execvp(argv[0], argv.data());
    perror("execvp");
    exit(1);
}

int main(int argc, char* argv[]) {
    if (argc < 2) {
        std::cerr << "usage: run-node-tool.sh <tool> [args...]" << std::endl;
        return 2;
    }

    std::string tool = argv[1];
    std::vector<std::string> tool_args;
    for (int i = 2; i < argc; ++i) {
        tool_args.push_back(argv[i]);
    }

    std::filesystem::path script_path = get_script_path(argv[0]);
    std::filesystem::path root_dir = std::filesystem::weakly_canonical(script_path.parent_path() / ".." / "..");

    if (std::filesystem::exists(root_dir / "pnpm-lock.yaml") && command_exists("pnpm")) {
        std::vector<std::string> args = {"pnpm", "exec", tool};
        args.insert(args.end(), tool_args.begin(), tool_args.end());
        exec_command(args);
    }

    if ((std::filesystem::exists(root_dir / "bun.lockb") || std::filesystem::exists(root_dir / "bun.lock")) && command_exists("bun")) {
        std::vector<std::string> args = {"bunx", "--bun", tool};
        args.insert(args.end(), tool_args.begin(), tool_args.end());
        exec_command(args);
    }

    if (command_exists("npm")) {
        std::vector<std::string> args = {"npm", "exec", "--", tool};
        args.insert(args.end(), tool_args.begin(), tool_args.end());
        exec_command(args);
    }

    if (command_exists("npx")) {
        std::vector<std::string> args = {"npx", tool};
        args.insert(args.end(), tool_args.begin(), tool_args.end());
        exec_command(args);
    }

    std::cerr << "Missing package manager: pnpm, bun, or npm required." << std::endl;
    return 1;
}
