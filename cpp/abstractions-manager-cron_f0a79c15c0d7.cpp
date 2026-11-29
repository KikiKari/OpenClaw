// abstraction-provenance: {"artifact_sha256": "10ff9ea1f26a50d457291514b6b9a5f4b719dff7b19bf503fb8f3b63137ec6c8", "source_sha256": "1b01ca0f5943b16d3905faf557953600ee54f15ecf1dc18c1461585eba94d376", "target_language": "cpp"}
// abstractions-manager-cron.sh — portiert nach cpp
// Quelle: shell, OpenClaw@gateway1:scripts/abstractions-manager-cron.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <cstdlib>
#include <iostream>
#include <fstream>
#include <unistd.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <fcntl.h>

int main(int argc, char* argv[]) {
    // Set PATH environment variable
    setenv("PATH", "/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin", 1);

    // Load environment variables from file
    std::ifstream env_file("/home/openclaw/.openclaw/.env");
    if (env_file.is_open()) {
        std::string line;
        while (std::getline(env_file, line)) {
            if (!line.empty() && line[0] != '#') {
                size_t pos = line.find('=');
                if (pos != std::string::npos) {
                    std::string key = line.substr(0, pos);
                    std::string value = line.substr(pos + 1);
                    setenv(key.c_str(), value.c_str(), 1);
                }
            }
        }
        env_file.close();
    }

    // Check required environment variable
    if (getenv("OPENROUTER_API_KEY") == nullptr) {
        std::cerr << "OPENROUTER_API_KEY fehlt" << std::endl;
        return 1;
    }

    // Set GITHUB_TOKEN from alternatives if not already set
    if (getenv("GITHUB_TOKEN") == nullptr) {
        const char* token = getenv("GH_TOKEN");
        if (token == nullptr) {
            token = getenv("GH_ACCESS_TOKEN");
        }
        if (token != nullptr) {
            setenv("GITHUB_TOKEN", token, 1);
        }
    }

    // Open lock file
    int lock_fd = open("/home/openclaw/.openclaw/locks/abstractions-manager.lock", O_CREAT | O_RDWR, 0644);
    if (lock_fd == -1) {
        perror("Failed to open lock file");
        return 1;
    }

    // Try to acquire exclusive lock non-blockingly
    if (flock(lock_fd, LOCK_EX | LOCK_NB) != 0) {
        close(lock_fd);
        std::cerr << "Could not acquire lock" << std::endl;
        return 1;
    }

    // Build argument list for python script
    char* python_args[argc + 3];
    python_args[0] = const_cast<char*>("/usr/bin/python3");
    python_args[1] = const_cast<char*>("/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py");
    
    for (int i = 1; i < argc; ++i) {
        python_args[i + 1] = argv[i];
    }
    python_args[argc + 2] = nullptr;

    // Execute python script
    execv("/usr/bin/python3", python_args);

    // If we reach here, execv failed
    perror("Failed to execute python script");
    close(lock_fd);
    return 1;
}
