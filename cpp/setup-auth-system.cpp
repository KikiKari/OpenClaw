// abstraction-provenance: {"artifact_sha256": "6529c8d017e8286c8235a78de24945a628f9d9ba724e1dff4befb46b2207b4df", "source_sha256": "cb5f3c66f2f8ef6dd2ba9a71832aceb3d4c3af596567dad4241cf94d8e3fd8ba", "target_language": "cpp"}
// setup-auth-system.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/setup-auth-system.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <cerrno>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <pwd.h>
#include <string>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#include <vector>

namespace fs = std::filesystem;

static fs::path resolveExecutable(const char* argv0) {
    fs::path supplied(argv0);
    if (supplied.has_parent_path()) {
        return fs::canonical(supplied);
    }

    const char* pathEnv = std::getenv("PATH");
    std::string path = pathEnv ? pathEnv : "";
    std::size_t start = 0;
    while (start <= path.size()) {
        const std::size_t end = path.find(':', start);
        const std::string component = path.substr(
            start, end == std::string::npos ? std::string::npos : end - start);
        fs::path candidate = (component.empty() ? fs::path(".") : fs::path(component)) / supplied;
        if (::access(candidate.c_str(), X_OK) == 0) {
            return fs::canonical(candidate);
        }
        if (end == std::string::npos) {
            break;
        }
        start = end + 1;
    }

    return fs::canonical(fs::absolute(supplied));
}

static std::string homeDirectory() {
    const char* home = std::getenv("HOME");
    if (home && *home) {
        return home;
    }
    const passwd* entry = ::getpwuid(::getuid());
    return entry && entry->pw_dir ? entry->pw_dir : "";
}

static int runCommand(const std::vector<std::string>& arguments) {
    if (arguments.empty()) {
        return 0;
    }

    pid_t pid = ::fork();
    if (pid < 0) {
        std::cerr << "fork: " << std::strerror(errno) << '\n';
        return 1;
    }

    if (pid == 0) {
        std::vector<char*> argv;
        argv.reserve(arguments.size() + 1);
        for (const std::string& argument : arguments) {
            argv.push_back(const_cast<char*>(argument.c_str()));
        }
        argv.push_back(nullptr);
        ::execvp(argv[0], argv.data());
        std::cerr << arguments[0] << ": " << std::strerror(errno) << '\n';
        _exit(errno == ENOENT ? 127 : 126);
    }

    int status = 0;
    while (::waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) {
            std::cerr << "waitpid: " << std::strerror(errno) << '\n';
            return 1;
        }
    }

    if (WIFEXITED(status)) {
        return WEXITSTATUS(status);
    }
    if (WIFSIGNALED(status)) {
        return 128 + WTERMSIG(status);
    }
    return 1;
}

static bool replaceEnvironmentLine(const fs::path& file,
                                   const std::string& marker,
                                   const std::string& value) {
    std::ifstream input(file, std::ios::binary);
    if (!input) {
        std::cerr << "sed: can't read " << file << ": " << std::strerror(errno) << '\n';
        return false;
    }

    std::string contents((std::istreambuf_iterator<char>(input)),
                         std::istreambuf_iterator<char>());
    if (input.bad()) {
        std::cerr << "Error reading " << file << '\n';
        return false;
    }

    std::string updated;
    updated.reserve(contents.size() + value.size());
    std::size_t lineStart = 0;

    while (lineStart < contents.size()) {
        const std::size_t newline = contents.find('\n', lineStart);
        const std::size_t lineEnd = newline == std::string::npos ? contents.size() : newline;
        std::string line = contents.substr(lineStart, lineEnd - lineStart);
        const std::size_t match = line.find(marker);

        if (match != std::string::npos) {
            const std::string matchedText = line.substr(match);
            std::string replacement;
            replacement.reserve(value.size());
            for (std::size_t i = 0; i < value.size(); ++i) {
                if (value[i] == '|') {
                    std::cerr << "sed: unterminated `s' command\n";
                    return false;
                }
                if (value[i] == '&') {
                    replacement += matchedText;
                } else if (value[i] == '\\' && i + 1 < value.size()) {
                    replacement += value[++i];
                } else {
                    replacement += value[i];
                }
            }
            line.replace(match, std::string::npos, replacement);
        }

        updated += line;
        if (newline != std::string::npos) {
            updated += '\n';
            lineStart = newline + 1;
        } else {
            lineStart = contents.size();
        }
    }

    std::ofstream output(file, std::ios::binary | std::ios::trunc);
    if (!output) {
        std::cerr << "sed: couldn't edit " << file << ": " << std::strerror(errno) << '\n';
        return false;
    }
    output.write(updated.data(), static_cast<std::streamsize>(updated.size()));
    if (!output) {
        std::cerr << "sed: couldn't write " << file << '\n';
        return false;
    }
    return true;
}

static void printLine(const std::string& text = "") {
    std::cout << text << '\n';
}

static bool readLine(std::string& value) {
    return static_cast<bool>(std::getline(std::cin, value));
}

int main(int argc, char* argv[]) {
    (void)argc;

    fs::path scriptDir;
    try {
        scriptDir = resolveExecutable(argv[0]).parent_path();
    } catch (const fs::filesystem_error& error) {
        std::cerr << error.what() << '\n';
        return 1;
    }

    const std::string scriptDirString = scriptDir.string();

    printLine("=== OpenClaw Auth System Setup ===");
    printLine();

    printLine("Step 1: Checking current auth status...");
    runCommand({(scriptDir / "claude-auth-status.sh").string(), "full"});
    printLine();

    printLine("Step 2: Long-lived token setup");
    printLine();
    printLine("Option A: Use 'claude setup-token' (recommended)");
    printLine("  - Creates a long-lived API token");
    printLine("  - No daily re-auth needed");
    printLine("  - Run: claude setup-token");
    printLine();
    printLine("Would you like to set up a long-lived token now? [y/N]");

    std::string setupToken;
    if (!readLine(setupToken)) {
        return 1;
    }

    if (!setupToken.empty() && (setupToken[0] == 'Y' || setupToken[0] == 'y')) {
        printLine();
        printLine("Opening https://console.anthropic.com/settings/api-keys");
        printLine("Create a new key or copy existing one, then paste below.");
        printLine();
        if (runCommand({"claude", "setup-token"}) != 0) {
            return 1;
        }
    }

    printLine();

    printLine("Step 3: Auth monitoring setup");
    printLine();
    printLine("The auth monitor checks expiry every 30 minutes and notifies you.");
    printLine();
    printLine("Configure notification channels:");
    printLine();

    printLine("  ntfy.sh: Free push notifications to your phone");
    printLine("  1. Install ntfy app on your phone");
    printLine("  2. Subscribe to a topic (e.g., 'openclaw-alerts')");
    printLine();
    printLine("Enter ntfy.sh topic (or leave blank to skip):");

    std::string ntfyTopic;
    if (!readLine(ntfyTopic)) {
        return 1;
    }

    printLine();
    printLine("  OpenClaw message: Send warning via OpenClaw itself");
    printLine("Enter your phone number for alerts (or leave blank to skip):");

    std::string phoneNumber;
    if (!readLine(phoneNumber)) {
        return 1;
    }

    const fs::path serviceFile = scriptDir / "systemd" / "openclaw-auth-monitor.service";
    if (!ntfyTopic.empty() &&
        !replaceEnvironmentLine(serviceFile, "# Environment=NOTIFY_NTFY=", ntfyTopic)) {
        return 1;
    }
    if (!phoneNumber.empty() &&
        !replaceEnvironmentLine(serviceFile, "# Environment=NOTIFY_PHONE=", phoneNumber)) {
        return 1;
    }

    const std::string home = homeDirectory();
    const fs::path userSystemd = fs::path(home) / ".config" / "systemd" / "user";

    printLine();
    printLine("Installing systemd timer...");

    std::error_code error;
    fs::create_directories(userSystemd, error);
    if (error) {
        std::cerr << "mkdir: " << error.message() << '\n';
        return 1;
    }

    for (const char* filename : {"openclaw-auth-monitor.service", "openclaw-auth-monitor.timer"}) {
        const fs::path source = scriptDir / "systemd" / filename;
        const fs::path destination = userSystemd / filename;
        error.clear();
        fs::copy_file(source, destination, fs::copy_options::overwrite_existing, error);
        if (error) {
            std::cerr << "cp: " << error.message() << '\n';
            return 1;
        }
    }

    if (runCommand({"systemctl", "--user", "daemon-reload"}) != 0) {
        return 1;
    }
    if (runCommand({"systemctl", "--user", "enable", "--now", "openclaw-auth-monitor.timer"}) != 0) {
        return 1;
    }

    printLine("Auth monitor installed and running.");
    printLine();

    printLine("Step 4: Termux widget setup (for phone)");
    printLine();
    printLine("To set up quick auth from your phone:");
    printLine();
    printLine("1. Install Termux and Termux:Widget from F-Droid");
    printLine("2. Create ~/.shortcuts/ directory in Termux:");
    printLine("   mkdir -p ~/.shortcuts");
    printLine();
    printLine("3. Copy the widget scripts:");
    printLine("   scp " + scriptDirString + "/termux-quick-auth.sh phone:~/.shortcuts/ClawdAuth");
    printLine("   scp " + scriptDirString + "/termux-auth-widget.sh phone:~/.shortcuts/ClawdAuth-Full");
    printLine();
    printLine("4. Make them executable on phone:");
    printLine("   ssh phone 'chmod +x ~/.shortcuts/Clawd*'");
    printLine();
    printLine("5. Add Termux:Widget to your home screen");
    printLine("6. Tap the widget to see your auth scripts");
    printLine();
    printLine("The quick widget (ClawdAuth) shows status and opens auth URL if needed.");
    printLine("The full widget (ClawdAuth-Full) provides guided re-auth flow.");
    printLine();

    printLine("=== Setup Complete ===");
    printLine();
    printLine("What's configured:");
    printLine("  - Auth status: " + scriptDirString + "/claude-auth-status.sh");
    printLine("  - Mobile re-auth: " + scriptDirString + "/mobile-reauth.sh");
    printLine("  - Auth monitor: systemctl --user status openclaw-auth-monitor.timer");
    printLine();
    printLine("Quick commands:");
    printLine("  Check auth:  " + scriptDirString + "/claude-auth-status.sh");
    printLine("  Re-auth:     " + scriptDirString + "/mobile-reauth.sh");
    printLine("  Test monitor: " + scriptDirString + "/auth-monitor.sh");
    printLine();

    return 0;
}
