// abstraction-provenance: {"artifact_sha256": "15e3b13a2c6951cc32ba9c0c1b48ab657ecb605abf6dd5e98a223a51bcf04379", "source_sha256": "55a6b11a1c41001ab69518efe2fe586d5484853fb23644218e5c4780faa3abce", "target_language": "cpp"}
// lint.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/Swabble/scripts/lint.sh
// Erzeugt: 2026-12-07 durch ABSTRACTIONS_MANAGER.py

#include <cstdlib>
#include <filesystem>
#include <iostream>
#include <string>
#include <cerrno>
#include <cstdio>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

namespace fs = std::filesystem;

static bool is_executable_file(const std::string& path) {
    struct stat st;
    if (stat(path.c_str(), &st) != 0) {
        return false;
    }
    return S_ISREG(st.st_mode) && access(path.c_str(), X_OK) == 0;
}

static bool command_exists(const std::string& name) {
    if (name.find('/') != std::string::npos) {
        return is_executable_file(name);
    }

    const char* path_env = std::getenv("PATH");
    if (path_env == nullptr) {
        return false;
    }

    std::string path(path_env);
    std::size_t start = 0;

    while (true) {
        std::size_t end = path.find(':', start);
        std::string dir = (end == std::string::npos)
                              ? path.substr(start)
                              : path.substr(start, end - start);

        if (dir.empty()) {
            dir = ".";
        }

        if (is_executable_file(dir + "/" + name)) {
            return true;
        }

        if (end == std::string::npos) {
            break;
        }

        start = end + 1;
    }

    return false;
}

static int run_swiftlint(const std::string& config) {
    pid_t pid = fork();

    if (pid < 0) {
        std::cerr << "fork failed\n";
        return 1;
    }

    if (pid == 0) {
        std::string program = "swiftlint";
        std::string option = "--config";

        char* const argv[] = {
            const_cast<char*>(program.c_str()),
            const_cast<char*>(option.c_str()),
            const_cast<char*>(config.c_str()),
            nullptr,
        };

        execvp("swiftlint", argv);

        std::perror("swiftlint");
        _exit(127);
    }

    int status = 0;
    pid_t waited;

    do {
        waited = waitpid(pid, &status, 0);
    } while (waited < 0 && errno == EINTR);

    if (waited < 0) {
        std::cerr << "waitpid failed\n";
        return 1;
    }

    if (WIFEXITED(status)) {
        return WEXITSTATUS(status);
    }

    if (WIFSIGNALED(status)) {
        return 128 + WTERMSIG(status);
    }

    return 1;
}

int main(int argc, char* argv[]) {
    std::string script_arg = (argc > 0 && argv[0] != nullptr) ? argv[0] : "";

    fs::path script_path(script_arg);
    fs::path script_dir = script_path.parent_path();

    if (script_dir.empty()) {
        script_dir = ".";
    }

    fs::path root = script_dir / "..";

    std::error_code ec;
    fs::path absolute_root = fs::weakly_canonical(root, ec);

    if (ec) {
        absolute_root = fs::absolute(root, ec);
        if (ec) {
            absolute_root = root;
        }
    }

    fs::path config = absolute_root / ".swiftlint.yml";

    if (!command_exists("swiftlint")) {
        std::cerr << "swiftlint not installed\n";
        return 1;
    }

    return run_swiftlint(config.string());
}
