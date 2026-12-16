// abstraction-provenance: {"artifact_sha256": "f212a3a45e00cf43f279bae0fcf2a1ed9a570002a1e56b8c0c2b9cbd888fbace", "source_sha256": "01aedba805640a8da46f95ff34358de36f3261c9fc8fe1b630ded2ce600458c7", "target_language": "cpp"}
// prepush-ci.sh — portiert nach cpp
// Quelle: shell, OpenClaw@gateway1:prepush-ci.sh
// Erzeugt: 2026-12-16 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <cstdlib>
#include <filesystem>
#include <stdexcept>
#include <sstream>
#include <iomanip>
#include <algorithm>
#include <array>

namespace fs = std::filesystem;

// Helper function to execute shell commands and capture output
std::string execute_command(const std::string& cmd) {
    std::array<char, 128> buffer;
    std::string result;
    FILE* pipe = popen(cmd.c_str(), "r");
    if (!pipe) {
        throw std::runtime_error("popen() failed!");
    }
    while (fgets(buffer.data(), buffer.size(), pipe) != nullptr) {
        result += buffer.data();
    }
    int exit_code = pclose(pipe);
    if (exit_code != 0) {
        // Ignore non-zero exit codes for commands that may legitimately fail (e.g., git diff with no changes)
        // But for most commands, we want to fail fast.
        // We'll handle this per-command basis.
    }
    // Trim trailing newline
    while (!result.empty() && (result.back() == '\n' || result.back() == '\r')) {
        result.pop_back();
    }
    return result;
}

// Helper to run a command and print it first
void run_step(const std::string& cmd) {
    std::cout << "\n==> " << cmd << std::endl;
    int ret = std::system(cmd.c_str());
    if (ret != 0) {
        throw std::runtime_error("Command failed: " + cmd);
    }
}

// Check if protocol files changed after generation
void run_protocol_ci_mirror() {
    std::vector<std::string> targets = {
        "dist/protocol.schema.json",
        "apps/macos/Sources/OpenClawProtocol/GatewayModels.swift",
        "apps/shared/OpenClawKit/Sources/OpenClawProtocol/GatewayModels.swift"
    };

    std::string before;
    {
        std::string cmd = "git diff --no-ext-diff -- ";
        for (const auto& t : targets) {
            cmd += "\"" + t + "\" ";
        }
        before = execute_command(cmd);
    }

    run_step("pnpm protocol:gen");
    run_step("pnpm protocol:gen:swift");

    std::string after;
    {
        std::string cmd = "git diff --no-ext-diff -- ";
        for (const auto& t : targets) {
            cmd += "\"" + t + "\" ";
        }
        after = execute_command(cmd);
    }

    if (before != after) {
        std::cerr << "Protocol generation changed tracked outputs beyond the pre-run worktree." << std::endl;
        std::cerr << "Refresh generated protocol files and include the updated outputs before pushing." << std::endl;
        std::string diff_cmd = "git --no-pager diff -- ";
        for (const auto& t : targets) {
            diff_cmd += "\"" + t + "\" ";
        }
        std::cout << execute_command(diff_cmd) << std::endl;
        throw std::runtime_error("Protocol files changed unexpectedly.");
    }
}

// Check if native Swift files changed
bool has_native_swift_changes() {
    // Try comparing against origin/main
    {
        try {
            execute_command("git rev-parse --verify --quiet origin/main >/dev/null 2>&1");
            std::string cmd = "git diff --name-only --relative origin/main...HEAD -- apps/macos apps/ios apps/shared/OpenClawKit | grep -q .";
            int ret = std::system(cmd.c_str());
            if (ret == 0) {
                return true;
            }
        } catch (...) {
            // Ignore errors; fallback to next method
        }
    }

    // Try comparing against HEAD^
    {
        try {
            execute_command("git rev-parse --verify --quiet HEAD^ >/dev/null 2>&1");
            std::string cmd = "git diff --name-only --relative HEAD^..HEAD -- apps/macos apps/ios apps/shared/OpenClawKit | grep -q .";
            int ret = std::system(cmd.c_str());
            if (ret == 0) {
                return true;
            }
        } catch (...) {
            // Ignore errors; fallback to next method
        }
    }

    // Fallback: check if any Swift files changed in HEAD
    {
        std::string cmd = "git show --name-only --relative --pretty='' HEAD -- apps/macos apps/ios apps/shared/OpenClawKit | grep -q .";
        int ret = std::system(cmd.c_str());
        return ret == 0;
    }
}

void run_linux_ci_mirror() {
    run_step("pnpm check");
    run_step("pnpm build:strict-smoke");
    run_step("pnpm lint:ui:no-raw-window-open");
    run_protocol_ci_mirror();
    run_step("pnpm canvas:a2ui:bundle");
    run_step("pnpm exec vitest run --config test/vitest/vitest.extensions.config.ts --maxWorkers=1");
    run_step("env CI=true pnpm exec vitest run --config test/vitest/vitest.unit.config.ts --maxWorkers=1");

    std::cout << "\n==> OPENCLAW_VITEST_MAX_WORKERS=" 
              << (std::getenv("OPENCLAW_VITEST_MAX_WORKERS") ? std::getenv("OPENCLAW_VITEST_MAX_WORKERS") : "1")
              << " NODE_OPTIONS=" 
              << (std::getenv("NODE_OPTIONS") ? std::getenv("NODE_OPTIONS") : "---max-old-space-size=6144")
              << " pnpm test" << std::endl;

    std::string env_vars = "";
    if (std::getenv("OPENCLAW_VITEST_MAX_WORKERS")) {
        env_vars += "OPENCLAW_VITEST_MAX_WORKERS=" + std::string(std::getenv("OPENCLAW_VITEST_MAX_WORKERS")) + " ";
    } else {
        env_vars += "OPENCLAW_VITEST_MAX_WORKERS=1 ";
    }
    if (std::getenv("NODE_OPTIONS")) {
        env_vars += "NODE_OPTIONS=" + std::string(std::getenv("NODE_OPTIONS"));
    } else {
        env_vars += "NODE_OPTIONS=---max-old-space-size=6144";
    }

    std::string cmd = env_vars + " pnpm test";
    int ret = std::system(cmd.c_str());
    if (ret != 0) {
        throw std::runtime_error("pnpm test failed");
    }
}

void run_macos_ci_mirror() {
    const char* skip_env = std::getenv("OPENCLAW_PREPUSH_SKIP_MACOS");
    if (skip_env && std::string(skip_env) == "1") {
        std::cout << "\n==> Skipping macOS mirror because OPENCLAW_PREPUSH_SKIP_MACOS=1" << std::endl;
        return;
    }

    std::string uname_s = execute_command("uname -s");
    if (uname_s != "Darwin") {
        std::cout << "\n==> Skipping macOS mirror on non-Darwin host" << std::endl;
        return;
    }

    if (!has_native_swift_changes()) {
        std::cout << "\n==> Skipping macOS mirror because no native Swift paths changed" << std::endl;
        return;
    }

    run_step("swiftlint --config .swiftlint.yml");
    run_step("swiftformat --lint apps/macos/Sources --config .swiftformat");
    run_step("swift build --package-path apps/macos --configuration release");
    run_step("swift test --package-path apps/macos --parallel");
}

int main() {
    try {
        // Ensure we're in the git root
        std::string root_dir = execute_command("git rev-parse --show-toplevel 2>/dev/null || pwd");
        if (!root_dir.empty()) {
            fs::current_path(root_dir);
        }

        run_linux_ci_mirror();
        run_macos_ci_mirror();
        return 0;
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }
}
