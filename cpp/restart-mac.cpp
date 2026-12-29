// abstraction-provenance: {"artifact_sha256": "e81f97a1227d519795cc0c9e95a85159ee4a4fa52383f74989404684054012aa", "source_sha256": "fbf046d1988d19407db864ee85d468151b410a1dc1cab4374f1f8119c6fb9897", "target_language": "cpp"}
// restart-mac.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/restart-mac.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>
#include <cstdlib>
#include <csignal>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <pwd.h>
#include <cstring>
#include <algorithm>
#include <filesystem>
#include <map>
#include <chrono>
#include <thread>
#include <iomanip>
#include <sstream>

namespace fs = std::filesystem;

// Helper functions
std::string trim(const std::string& str) {
    size_t first = str.find_first_not_of(" \t\n\r");
    if (first == std::string::npos) return "";
    size_t last = str.find_last_not_of(" \t\n\r");
    return str.substr(first, last - first + 1);
}

std::string exec(const std::string& cmd) {
    std::array<char, 128> buffer;
    std::string result;
    FILE* pipe = popen(cmd.c_str(), "r");
    if (!pipe) return "";
    while (fgets(buffer.data(), buffer.size(), pipe) != nullptr) {
        result += buffer.data();
    }
    pclose(pipe);
    return trim(result);
}

std::vector<std::string> split(const std::string& s, char delimiter) {
    std::vector<std::string> tokens;
    std::string token;
    std::istringstream tokenStream(s);
    while (std::getline(tokenStream, token, delimiter)) {
        tokens.push_back(token);
    }
    return tokens;
}

std::string getEnv(const std::string& name, const std::string& defaultValue = "") {
    const char* val = std::getenv(name.c_str());
    return val ? std::string(val) : defaultValue;
}

std::string getHome() {
    const char* home = std::getenv("HOME");
    if (!home) {
        struct passwd* pwd = getpwuid(getuid());
        if (pwd) home = pwd->pw_dir;
    }
    return home ? std::string(home) : "/tmp";
}

std::string getRootDir() {
    std::string scriptPath = fs::current_path().string();
    fs::path p(scriptPath);
    if (p.has_parent_path()) {
        return p.parent_path().string();
    }
    return "";
}

std::string sha256(const std::string& str) {
    // Simple SHA-256 implementation using system shasum
    std::string cmd = "printf '%s' '" + str + "' | shasum -a 256 | cut -c1-8";
    return exec(cmd);
}

bool fileExists(const std::string& path) {
    std::ifstream f(path);
    return f.good();
}

bool dirExists(const std::string& path) {
    struct stat info;
    return stat(path.c_str(), &info) == 0 && (info.st_mode & S_IFDIR);
}

void log(const std::string& msg) {
    std::cout << msg << std::endl;
}

void fail(const std::string& msg) {
    std::cerr << "ERROR: " << msg << std::endl;
    exit(1);
}

void runStep(const std::string& label, const std::string& cmd) {
    log("==> " + label);
    int ret = system(cmd.c_str());
    if (ret != 0) {
        fail(label + " failed");
    }
}

std::string escapeShellArg(const std::string& arg) {
    std::string result = "'";
    for (char c : arg) {
        if (c == '\'') {
            result += "'\"'\"'";
        } else {
            result += c;
        }
    }
    result += "'";
    return result;
}

// Global variables
std::string rootDir;
std::string appBundle;
std::string appProcessPattern = "OpenClaw.app/Contents/MacOS/OpenClaw";
std::string debugProcessPattern;
std::string localProcessPattern;
std::string releaseProcessPattern;
std::string launchAgent = getHome() + "/Library/LaunchAgents/ai.openclaw.mac.plist";
std::string lockKey;
std::string lockDir;
std::string lockPidFile;
int wait_for_lock = 0;
std::string logPath = getEnv("OPENCLAW_RESTART_LOG", "/tmp/openclaw-restart.log");
int no_sign = 0;
int sign = 0;
int auto_detect_signing = 1;
std::string gateway_wait_seconds = getEnv("OPENCLAW_GATEWAY_WAIT_SECONDS", "0");
std::string launchagent_disable_marker = getHome() + "/.openclaw/disable-launchagent";
int attach_only = 1;

void cleanup() {
    if (dirExists(lockDir)) {
        std::string rm_cmd = "rm -rf " + escapeShellArg(lockDir);
        system(rm_cmd.c_str());
    }
}

void acquireLock() {
    while (true) {
        if (mkdir(lockDir.c_str(), 0755) == 0) {
            std::ofstream pidFile(lockPidFile);
            if (pidFile) {
                pidFile << getpid();
                pidFile.close();
            }
            return;
        }

        std::string existing_pid_str;
        if (fileExists(lockPidFile)) {
            std::ifstream pidFile(lockPidFile);
            if (pidFile) {
                std::getline(pidFile, existing_pid_str);
                existing_pid_str = trim(existing_pid_str);
            }
        }

        if (!existing_pid_str.empty()) {
            int existing_pid = std::stoi(existing_pid_str);
            if (kill(existing_pid, 0) == 0) {
                if (wait_for_lock == 1) {
                    log("==> Another restart is running (pid " + existing_pid_str + "); waiting...");
                    while (kill(existing_pid, 0) == 0) {
                        std::this_thread::sleep_for(std::chrono::seconds(1));
                    }
                    continue;
                }
                log("==> Another restart is running (pid " + existing_pid_str + "); re-run with --wait.");
                exit(0);
            }
        }

        std::string rm_cmd = "rm -rf " + escapeShellArg(lockDir);
        system(rm_cmd.c_str());
    }
}

bool checkSigningKeys() {
    std::string cmd = "security find-identity -p codesigning -v 2>/dev/null | grep -Eq '(Developer ID Application|Apple Distribution|Apple Development)'";
    return system(cmd.c_str()) == 0;
}

void killAllOpenClaw() {
    for (int i = 0; i < 10; ++i) {
        std::string pkill_cmd = "pkill -f " + escapeShellArg(appProcessPattern) + " 2>/dev/null || true";
        system(pkill_cmd.c_str());
        pkill_cmd = "pkill -f " + escapeShellArg(debugProcessPattern) + " 2>/dev/null || true";
        system(pkill_cmd.c_str());
        pkill_cmd = "pkill -f " + escapeShellArg(localProcessPattern) + " 2>/dev/null || true";
        system(pkill_cmd.c_str());
        pkill_cmd = "pkill -f " + escapeShellArg(releaseProcessPattern) + " 2>/dev/null || true";
        system(pkill_cmd.c_str());
        pkill_cmd = "pkill -x OpenClaw 2>/dev/null || true";
        system(pkill_cmd.c_str());

        std::string pgrep_cmd = "pgrep -f " + escapeShellArg(appProcessPattern) + " >/dev/null 2>&1";
        bool found = system(pgrep_cmd.c_str()) == 0;
        pgrep_cmd = "pgrep -f " + escapeShellArg(debugProcessPattern) + " >/dev/null 2>&1";
        found = found || (system(pgrep_cmd.c_str()) == 0);
        pgrep_cmd = "pgrep -f " + escapeShellArg(localProcessPattern) + " >/dev/null 2>&1";
        found = found || (system(pgrep_cmd.c_str()) == 0);
        pgrep_cmd = "pgrep -f " + escapeShellArg(releaseProcessPattern) + " >/dev/null 2>&1";
        found = found || (system(pgrep_cmd.c_str()) == 0);
        pgrep_cmd = "pgrep -x OpenClaw >/dev/null 2>&1";
        found = found || (system(pgrep_cmd.c_str()) == 0);

        if (!found) return;
        std::this_thread::sleep_for(std::chrono::milliseconds(300));
    }
}

void stopLaunchAgent() {
    std::string cmd = "launchctl bootout gui/" + std::to_string(getuid()) + "/ai.openclaw.mac 2>/dev/null || true";
    system(cmd.c_str());
}

void chooseAppBundle() {
    if (!appBundle.empty() && dirExists(appBundle)) {
        return;
    }

    if (dirExists("/Applications/OpenClaw.app")) {
        appBundle = "/Applications/OpenClaw.app";
        return;
    }

    std::string distPath = rootDir + "/dist/OpenClaw.app";
    if (dirExists(distPath)) {
        appBundle = distPath;
        if (!dirExists(appBundle + "/Contents/Frameworks/Sparkle.framework")) {
            fail("dist/OpenClaw.app missing Sparkle after packaging");
        }
        return;
    }

    fail("App bundle not found. Set OPENCLAW_APP_BUNDLE to your installed OpenClaw.app");
}

std::string getGatewayPort() {
    std::string nodeScript = R"(
const fs = require("node:fs");
const path = require("node:path");
try {
  const raw = fs.readFileSync(path.join(process.env.HOME, ".openclaw", "openclaw.json"), "utf8");
  const cfg = JSON.parse(raw);
  const port = cfg && cfg.gateway && typeof cfg.gateway.port === "number" ? cfg.gateway.port : 18789;
  process.stdout.write(String(port));
} catch {
  process.stdout.write("18789");
}
)";
    std::string cmd = "cd " + escapeShellArg(rootDir) + " && node -e " + escapeShellArg(nodeScript);
    return exec(cmd);
}

int main(int argc, char* argv[]) {
    // Set up signal handlers
    signal(SIGINT, [](int) { cleanup(); exit(1); });
    signal(SIGTERM, [](int) { cleanup(); exit(1); });

    // Initialize paths
    rootDir = getRootDir();
    if (rootDir.empty()) {
        fail("Failed to determine root directory");
    }

    debugProcessPattern = rootDir + "/apps/macos/.build/debug/OpenClaw";
    localProcessPattern = rootDir + "/apps/macos/.build-local/debug/OpenClaw";
    releaseProcessPattern = rootDir + "/apps/macos/.build/release/OpenClaw";

    lockKey = sha256(rootDir);
    std::string tmpDir = getEnv("TMPDIR", "/tmp");
    lockDir = tmpDir + "/openclaw-restart-" + lockKey;
    lockPidFile = lockDir + "/pid";

    // Parse arguments
    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "--wait" || arg == "-w") {
            wait_for_lock = 1;
        } else if (arg == "--no-sign") {
            no_sign = 1;
            auto_detect_signing = 0;
        } else if (arg == "--sign") {
            sign = 1;
            auto_detect_signing = 0;
        } else if (arg == "--attach-only") {
            attach_only = 1;
        } else if (arg == "--no-attach-only") {
            attach_only = 0;
        } else if (arg == "--help" || arg == "-h") {
            log("Usage: restart-mac [--wait] [--no-sign] [--sign] [--attach-only|--no-attach-only]");
            log("  --wait    Wait for other restart to complete instead of exiting");
            log("  --no-sign Force no code signing (fastest for development)");
            log("  --sign    Force code signing (will fail if no signing key available)");
            log("  --attach-only    Launch app with --attach-only (skip launchd install)");
            log("  --no-attach-only Launch app without attach-only override");
            log("");
            log("Env:");
            log("  OPENCLAW_GATEWAY_WAIT_SECONDS=0  Wait time before gateway port check (unsigned only)");
            log("");
            log("Unsigned recovery:");
            log("  node openclaw.mjs daemon install --force --runtime node");
            log("  node openclaw.mjs daemon restart");
            log("");
            log("Reset unsigned overrides:");
            log("  rm ~/.openclaw/disable-launchagent");
            log("");
            log("Default behavior: Auto-detect signing keys, fallback to --no-sign if none found");
            return 0;
        }
    }

    if (no_sign == 1 && sign == 1) {
        fail("Cannot use --sign and --no-sign together");
    }

    // Setup logging
    std::string logDir = fs::path(logPath).parent_path().string();
    if (!logDir.empty()) {
        fs::create_directories(logDir);
    }
    std::remove(logPath.c_str());

    // Redirect stdout/stderr to log file and console
    std::ofstream logFile(logPath);
    std::streambuf* coutbuf = std::cout.rdbuf();
    std::streambuf* cerrbuf = std::cerr.rdbuf();
    std::cout.rdbuf(logFile.rdbuf());
    std::cerr.rdbuf(logFile.rdbuf());

    log("==> Log: " + logPath);
    if (no_sign == 1) {
        log("==> Using --no-sign (unsigned flow enabled)");
    }
    if (attach_only == 1) {
        log("==> Using --attach-only (skip launchd install)");
    }

    // Restore original streams for system calls that need them
    std::cout.rdbuf(coutbuf);
    std::cerr.rdbuf(cerrbuf);

    acquireLock();

    // Kill all running instances
    log("==> Killing existing OpenClaw instances");
    killAllOpenClaw();
    stopLaunchAgent();

    // Bundle canvas a2ui
    runStep("bundle canvas a2ui", "cd " + escapeShellArg(rootDir) + " && pnpm canvas:a2ui:bundle");

    // Clean build cache and rebuild
    runStep("clean build cache", "cd " + escapeShellArg(rootDir) + "/apps/macos && rm -rf .build .build-swift .swiftpm 2>/dev/null || true");
    runStep("swift build", "cd " + escapeShellArg(rootDir) + "/apps/macos && swift build -q --product OpenClaw");

    // Auto-detect signing keys
    if (auto_detect_signing == 1) {
        if (checkSigningKeys()) {
            log("==> Signing keys detected, will code sign");
            sign = 1;
        } else {
            log("==> No signing keys found, will skip code signing (--no-sign)");
            no_sign = 1;
        }
    }

    // Setup signing environment
    if (no_sign == 1) {
        setenv("ALLOW_ADHOC_SIGNING", "1", 1);
        setenv("SIGN_IDENTITY", "-", 1);
        fs::create_directories(getHome() + "/.openclaw");
        runStep("disable launchagent writes", "/usr/bin/touch " + escapeShellArg(launchagent_disable_marker));
    } else if (sign == 1) {
        if (!checkSigningKeys()) {
            fail("No signing identity found. Use --no-sign or install a signing key.");
        }
        unsetenv("ALLOW_ADHOC_SIGNING");
        unsetenv("SIGN_IDENTITY");
    }

    // Package app
    runStep("package app", "cd " + escapeShellArg(rootDir) + " && SKIP_TSC=" + getEnv("SKIP_TSC", "1") + " " + escapeShellArg(rootDir) + "/scripts/package-mac-app.sh");

    // Choose app bundle
    chooseAppBundle();

    // Clear launchagent disable marker if signed and not attach-only
    if (no_sign != 1 && attach_only != 1 && fileExists(launchagent_disable_marker)) {
        runStep("clear launchagent disable marker", "/bin/rm -f " + escapeShellArg(launchagent_disable_marker));
    }

    // Handle unsigned gateway setup
    if (no_sign == 1 && attach_only != 1) {
        runStep("install gateway launch agent (unsigned)", "cd " + escapeShellArg(rootDir) + " && node openclaw.mjs daemon install --force --runtime node");
        runStep("restart gateway daemon (unsigned)", "cd " + escapeShellArg(rootDir) + " && node openclaw.mjs daemon restart");
        if (std::stoi(gateway_wait_seconds) > 0) {
            runStep("wait for gateway (unsigned)", "sleep " + gateway_wait_seconds);
        }
        std::string gatewayPort = getGatewayPort();
        runStep("verify gateway port " + gatewayPort + " (unsigned)", "lsof -iTCP:" + gatewayPort + " -sTCP:LISTEN | head -n 5 || true");
    }

    // Build launch args
    std::string attachOnlyArgs = "";
    if (attach_only == 1) {
        attachOnlyArgs = "--args --attach-only";
    }

    // Launch app
    runStep("launch app", "env -i HOME=" + escapeShellArg(getHome()) + " USER=" + escapeShellArg(getenv("USER") ? getenv("USER") : "") + " LOGNAME=" + escapeShellArg(getenv("LOGNAME") ? getenv("LOGNAME") : "") + " TMPDIR=" + escapeShellArg(getEnv("TMPDIR", "/tmp")) + " PATH=/usr/bin:/bin:/usr/sbin:/sbin LANG=" + escapeShellArg(getEnv("LANG", "en_US.UTF-8")) + " /usr/bin/open " + escapeShellArg(appBundle) + " " + attachOnlyArgs);

    // Verify app is alive
    std::this_thread::sleep_for(std::chrono::milliseconds(1500));
    std::string pgrep_cmd = "pgrep -f " + escapeShellArg(appProcessPattern) + " >/dev/null 2>&1";
    if (system(pgrep_cmd.c_str()) == 0) {
        log("OK: OpenClaw is running.");
    } else {
        fail("App exited immediately. Check " + logPath + " or Console.app (User Reports).");
    }

    // Show gateway launch agent args if unsigned and not attach-only
    if (no_sign == 1 && attach_only != 1) {
        runStep("show gateway launch agent args (unsigned)", "/usr/bin/plutil -p '" + getHome() + "/Library/LaunchAgents/ai.openclaw.gateway.plist' | head -n 40 || true");
    }

    // Cleanup
    cleanup();

    return 0;
}
