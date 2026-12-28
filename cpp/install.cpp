// abstraction-provenance: {"artifact_sha256": "0f8435c84306f48ad5aa33770927324daa44270b0500b499afbf7cafa36e8e51", "source_sha256": "92e4e42c094acdc50020eef437d7e6411d917a345927787d9c87ff5e7e69ae45", "target_language": "cpp"}
// install.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/install.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <map>
#include <algorithm>
#include <cstdlib>
#include <cstdio>
#include <cstring>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <fstream>
#include <sstream>
#include <random>
#include <ctime>
#include <filesystem>
#include <iomanip>

namespace fs = std::filesystem;

// Color codes
const std::string BOLD = "\033[1m";
const std::string ACCENT = "\033[38;2;255;77;77m";       // coral-bright  #ff4d4d
const std::string ACCENT_BRIGHT = "\033[38;2;255;110;110m"; // lighter coral
const std::string INFO = "\033[38;2;136;146;176m";       // text-secondary #8892b0
const std::string SUCCESS = "\033[38;2;0;229;204m";      // cyan-bright   #00e5cc
const std::string WARN = "\033[38;2;255;176;32m";        // amber (no site equiv, keep warm)
const std::string ERROR = "\033[38;2;230;57;70m";        // coral-mid     #e63946
const std::string MUTED = "\033[38;2;90;100;128m";       // text-muted    #5a6480
const std::string NC = "\033[0m"; // No Color

// Global variables
std::string GUM_VERSION = "0.17.0";
std::string GUM = "";
std::string GUM_STATUS = "skipped";
std::string GUM_REASON = "";
std::string LAST_NPM_INSTALL_CMD = "";
std::string TAGLINE = "";
std::vector<std::string> TAGLINES;
std::string HOLIDAY_NEW_YEAR = "New Year's Day: New year, new config—same old EADDRINUSE, but this time we resolve it like grown-ups.";
std::string HOLIDAY_LUNAR_NEW_YEAR = "Lunar New Year: May your builds be lucky, your branches prosperous, and your merge conflicts chased away with fireworks.";
std::string HOLIDAY_CHRISTMAS = "Christmas: Ho ho ho—Santa's little claw-sistant is here to ship joy, roll back chaos, and stash the keys safely.";
std::string HOLIDAY_EID = "Eid al-Fitr: Celebration mode: queues cleared, tasks completed, and good vibes committed to main with clean history.";
std::string HOLIDAY_DIWALI = "Diwali: Let the logs sparkle and the bugs flee—today we light up the terminal and ship with pride.";
std::string HOLIDAY_EASTER = "Easter: I found your missing environment variable—consider it a tiny CLI egg hunt with fewer jellybeans.";
std::string HOLIDAY_HANUKKAH = "Hanukkah: Eight nights, eight retries, zero shame—may your gateway stay lit and your deployments stay peaceful.";
std::string HOLIDAY_HALLOWEEN = "Halloween: Spooky season: beware haunted dependencies, cursed caches, and the ghost of node_modules past.";
std::string HOLIDAY_THANKSGIVING = "Thanksgiving: Grateful for stable ports, working DNS, and a bot that reads the logs so nobody has to.";
std::string HOLIDAY_VALENTINES = "Valentine's Day: Roses are typed, violets are piped—I'll automate the chores so you can spend time with humans.";

int NO_ONBOARD = 0;
int NO_PROMPT = 0;
int DRY_RUN = 0;
std::string INSTALL_METHOD = "";
std::string OPENCLAW_VERSION = "latest";
int USE_BETA = 0;
std::string GIT_DIR_DEFAULT = fs::path(getenv("HOME")).string() + "/openclaw";
std::string GIT_DIR = GIT_DIR_DEFAULT;
int GIT_UPDATE = 1;
std::string SHARP_IGNORE_GLOBAL_LIBVIPS = "1";
std::string NPM_LOGLEVEL = "error";
std::string NPM_SILENT_FLAG = "--silent";
int VERBOSE = 0;
int VERIFY_INSTALL = 0;
std::string OPENCLAW_BIN = "";
std::vector<std::string> PNPM_CMD;
int HELP = 0;

// Helper functions
std::string trim(const std::string& str) {
    size_t first = str.find_first_not_of(' ');
    if (first == std::string::npos) return "";
    size_t last = str.find_last_not_of(' ');
    return str.substr(first, (last - first + 1));
}

std::string exec(const std::string& cmd) {
    std::array<char, 128> buffer;
    std::string result;
    FILE* pipe = popen(cmd.c_str(), "r");
    if (!pipe) throw std::runtime_error("popen() failed!");
    while (fgets(buffer.data(), buffer.size(), pipe) != nullptr) {
        result += buffer.data();
    }
    pclose(pipe);
    return trim(result);
}

bool file_exists(const std::string& path) {
    std::ifstream f(path);
    return f.good();
}

bool directory_exists(const std::string& path) {
    struct stat info;
    return (stat(path.c_str(), &info) == 0 && (info.st_mode & S_IFDIR));
}

bool is_executable(const std::string& path) {
    return access(path.c_str(), X_OK) == 0;
}

std::string get_env(const std::string& name, const std::string& default_val = "") {
    const char* val = getenv(name.c_str());
    return val ? val : default_val;
}

void print_colored(const std::string& color, const std::string& msg) {
    std::cout << color << msg << NC << std::endl;
}

void ui_info(const std::string& msg) {
    if (!GUM.empty()) {
        std::cout << "INFO: " << msg << std::endl;
    } else {
        std::cout << MUTED << "·" << NC << " " << msg << std::endl;
    }
}

void ui_warn(const std::string& msg) {
    if (!GUM.empty()) {
        std::cout << "WARN: " << msg << std::endl;
    } else {
        std::cout << WARN << "!" << NC << " " << msg << std::endl;
    }
}

void ui_success(const std::string& msg) {
    if (!GUM.empty()) {
        std::cout << "✓ " << msg << std::endl;
    } else {
        std::cout << SUCCESS << "✓" << NC << " " << msg << std::endl;
    }
}

void ui_error(const std::string& msg) {
    if (!GUM.empty()) {
        std::cout << "ERROR: " << msg << std::endl;
    } else {
        std::cout << ERROR << "✗" << NC << " " << msg << std::endl;
    }
}

void ui_section(const std::string& title) {
    if (!GUM.empty()) {
        std::cout << title << std::endl;
    } else {
        std::cout << std::endl << ACCENT << BOLD << title << NC << std::endl;
    }
}

void ui_stage(const std::string& title, int& stage_current, int stage_total) {
    stage_current++;
    ui_section("[" + std::to_string(stage_current) + "/" + std::to_string(stage_total) + "] " + title);
}

void ui_kv(const std::string& key, const std::string& value) {
    if (!GUM.empty()) {
        std::cout << key << ": " << value << std::endl;
    } else {
        std::cout << MUTED << key << ":" << NC << " " << value << std::endl;
    }
}

void ui_panel(const std::string& content) {
    if (!GUM.empty()) {
        std::cout << content << std::endl;
    } else {
        std::cout << content << std::endl;
    }
}

void ui_celebrate(const std::string& msg) {
    if (!GUM.empty()) {
        std::cout << msg << std::endl;
    } else {
        std::cout << SUCCESS << BOLD << msg << NC << std::endl;
    }
}

// Detect OS
std::string detect_os() {
    std::string os_type = get_env("OSTYPE", "");
    if (os_type.find("darwin") != std::string::npos) {
        return "macos";
    } else if (os_type.find("linux") != std::string::npos || !get_env("WSL_DISTRO_NAME", "").empty()) {
        return "linux";
    }
    return "unknown";
}

// Detect architecture
std::string detect_arch() {
    std::string arch = exec("uname -m");
    if (arch.find("x86_64") != std::string::npos || arch.find("amd64") != std::string::npos) {
        return "x86_64";
    } else if (arch.find("arm64") != std::string::npos || arch.find("aarch64") != std::string::npos) {
        return "arm64";
    } else if (arch.find("i386") != std::string::npos || arch.find("i686") != std::string::npos) {
        return "i386";
    } else if (arch.find("armv7l") != std::string::npos || arch.find("armv7") != std::string::npos) {
        return "armv7";
    } else if (arch.find("armv6l") != std::string::npos || arch.find("armv6") != std::string::npos) {
        return "armv6";
    }
    return "unknown";
}

// Download file
bool download_file(const std::string& url, const std::string& output) {
    std::string downloader = get_env("DOWNLOADER", "");
    if (downloader.empty()) {
        if (exec("which curl").empty() == false) {
            downloader = "curl";
        } else if (exec("which wget").empty() == false) {
            downloader = "wget";
        } else {
            ui_error("Missing downloader (curl or wget required)");
            return false;
        }
    }

    std::string cmd;
    if (downloader == "curl") {
        cmd = "curl -fsSL --proto '=https' --tlsv1.2 --retry 3 --retry-delay 1 --retry-connrefused -o " + output + " " + url;
    } else {
        cmd = "wget -q --https-only --secure-protocol=TLSv1_2 --tries=3 --timeout=20 -O " + output + " " + url;
    }
    
    int result = system(cmd.c_str());
    return result == 0;
}

// Bootstrap gum
bool bootstrap_gum_temp() {
    GUM = "";
    GUM_STATUS = "skipped";
    GUM_REASON = "";

    if (NO_PROMPT == 1) {
        GUM_REASON = "non-interactive shell (auto-disabled)";
        return false;
    }

    if (getenv("NO_COLOR") || getenv("TERM") && std::string(getenv("TERM")) == "dumb") {
        GUM_REASON = "terminal does not support gum UI";
        return false;
    }

    if (exec("which gum").empty() == false) {
        GUM = "gum";
        GUM_STATUS = "found";
        GUM_REASON = "already installed";
        return true;
    }

    if (exec("which tar").empty() != false) {
        GUM_REASON = "tar not found";
        return false;
    }

    std::string os = detect_os();
    std::string arch = detect_arch();
    if (os == "unsupported" || arch == "unknown") {
        GUM_REASON = "unsupported os/arch (" + os + "/" + arch + ")";
        return false;
    }

    std::string asset = "gum_" + GUM_VERSION + "_" + os + "_" + arch + ".tar.gz";
    std::string base = "https://github.com/charmbracelet/gum/releases/download/v" + GUM_VERSION;
    std::string gum_tmpdir = "/tmp/gum_" + std::to_string(time(nullptr));
    mkdir(gum_tmpdir.c_str(), 0755);

    std::string asset_url = base + "/" + asset;
    std::string checksum_url = base + "/checksums.txt";
    std::string asset_path = gum_tmpdir + "/" + asset;
    std::string checksum_path = gum_tmpdir + "/checksums.txt";

    if (!download_file(asset_url, asset_path)) {
        GUM_REASON = "download failed";
        return false;
    }

    if (!download_file(checksum_url, checksum_path)) {
        GUM_REASON = "checksum unavailable or failed";
        return false;
    }

    // Verify checksum (simplified)
    std::string verify_cmd = "cd " + gum_tmpdir + " && sha256sum --ignore-missing -c checksums.txt";
    int result = system(verify_cmd.c_str());
    if (result != 0) {
        GUM_REASON = "checksum unavailable or failed";
        return false;
    }

    // Extract
    std::string extract_cmd = "cd " + gum_tmpdir + " && tar -xzf " + asset;
    result = system(extract_cmd.c_str());
    if (result != 0) {
        GUM_REASON = "extract failed";
        return false;
    }

    // Find gum binary
    std::string gum_path = gum_tmpdir + "/gum";
    if (!file_exists(gum_path)) {
        GUM_REASON = "gum binary missing after extract";
        return false;
    }

    chmod(gum_path.c_str(), 0755);
    if (!is_executable(gum_path)) {
        GUM_REASON = "gum binary is not executable";
        return false;
    }

    GUM = gum_path;
    GUM_STATUS = "installed";
    GUM_REASON = "temp, verified";
    return true;
}

// Print installer banner
void print_installer_banner() {
    if (!GUM.empty()) {
        std::cout << ACCENT << BOLD << "🦞 OpenClaw Installer" << NC << std::endl;
        std::cout << INFO << "  " << TAGLINE << NC << std::endl;
        std::cout << std::endl;
    } else {
        std::cout << ACCENT << BOLD << "  🦞 OpenClaw Installer" << NC << std::endl;
        std::cout << INFO << "  " << TAGLINE << NC << std::endl;
        std::cout << std::endl;
    }
}

// Print gum status
void print_gum_status() {
    if (GUM_STATUS == "found") {
        ui_success("gum available (" + GUM_REASON + ")");
    } else if (GUM_STATUS == "installed") {
        ui_success("gum bootstrapped (" + GUM_REASON + ", v" + GUM_VERSION + ")");
    } else {
        if (!GUM_REASON.empty() && GUM_REASON != "non-interactive shell (auto-disabled)") {
            ui_info("gum skipped (" + GUM_REASON + ")");
        }
    }
}

// Detect OS or die
void detect_os_or_die() {
    std::string OS = detect_os();
    if (OS == "unknown") {
        ui_error("Unsupported operating system");
        std::cout << "This installer supports macOS and Linux (including WSL)." << std::endl;
        std::cout << "For Windows, use: iwr -useb https://openclaw.ai/install.ps1 | iex" << std::endl;
        exit(1);
    }
    ui_success("Detected: " + OS);
}

// Check Node.js version
bool check_node_version() {
    std::string version = exec("node -v");
    if (version.empty()) return false;
    
    // Extract major version
    size_t pos = version.find('v');
    if (pos != std::string::npos) {
        version = version.substr(pos + 1);
    }
    pos = version.find('.');
    if (pos != std::string::npos) {
        version = version.substr(0, pos);
    }
    
    try {
        int major = std::stoi(version);
        return major >= 22;
    } catch (...) {
        return false;
    }
}

// Install Node.js
void install_node() {
    std::string OS = detect_os();
    if (OS == "macos") {
        ui_info("Installing Node.js via Homebrew");
        std::string cmd = "brew install node@24";
        int result = system(cmd.c_str());
        if (result != 0) {
            ui_error("Failed to install Node.js via Homebrew");
            exit(1);
        }
        ui_success("Node.js installed");
    } else if (OS == "linux") {
        ui_info("Installing Linux build tools (make/g++/cmake/python3)");
        std::string cmd = "sudo apt-get update -qq && sudo apt-get install -y -qq build-essential python3 make g++ cmake";
        int result = system(cmd.c_str());
        if (result != 0) {
            ui_warn("Continuing without auto-installing build tools");
        }
        
        ui_info("Installing Node.js via NodeSource");
        std::string tmp = "/tmp/nodesource_setup.sh";
        if (!download_file("https://deb.nodesource.com/setup_24.x", tmp)) {
            ui_error("Could not download NodeSource setup script");
            exit(1);
        }
        
        cmd = "sudo -E bash " + tmp + " && sudo apt-get install -y -qq nodejs";
        result = system(cmd.c_str());
        if (result != 0) {
            ui_error("Failed to install Node.js");
            exit(1);
        }
        ui_success("Node.js v24 installed");
    }
}

// Install OpenClaw via npm
bool install_openclaw_npm(const std::string& spec) {
    std::string cmd = "npm --loglevel " + NPM_LOGLEVEL + " --no-fund --no-audit install -g " + spec;
    if (!NPM_SILENT_FLAG.empty()) {
        cmd += " " + NPM_SILENT_FLAG;
    }
    
    int result = system(cmd.c_str());
    if (result != 0) {
        return false;
    }
    return true;
}

// Install OpenClaw from git
void install_openclaw_from_git(const std::string& repo_dir) {
    std::string repo_url = "https://github.com/openclaw/openclaw.git";
    
    if (!directory_exists(repo_dir)) {
        std::string cmd = "git clone " + repo_url + " " + repo_dir;
        int result = system(cmd.c_str());
        if (result != 0) {
            ui_error("Failed to clone OpenClaw repository");
            exit(1);
        }
    }
    
    if (GIT_UPDATE == 1) {
        std::string cmd = "git -C " + repo_dir + " pull --rebase";
        int result = system(cmd.c_str());
        if (result != 0) {
            ui_info("Failed to update repository");
        }
    }
    
    // Build OpenClaw
    std::string cmd = "cd " + repo_dir + " && pnpm install && pnpm build";
    int result = system(cmd.c_str());
    if (result != 0) {
        ui_warn("Build failed; continuing (CLI may still work)");
    }
    
    // Create wrapper script
    std::string wrapper_path = fs::path(getenv("HOME")).string() + "/.local/bin/openclaw";
    std::ofstream wrapper(wrapper_path);
    wrapper << "#!/usr/bin/env bash\n";
    wrapper << "set -euo pipefail\n";
    wrapper << "exec node " << repo_dir << "/dist/entry.js \"$@\"\n";
    wrapper.close();
    
    chmod(wrapper_path.c_str(), 0755);
    ui_success("OpenClaw wrapper installed to $HOME/.local/bin/openclaw");
}

// Main function
int main(int argc, char* argv[]) {
    // Parse arguments
    for (int i = 1; i < argc; i++) {
        std::string arg = argv[i];
        if (arg == "--no-onboard") {
            NO_ONBOARD = 1;
        } else if (arg == "--dry-run") {
            DRY_RUN = 1;
        } else if (arg == "--verbose") {
            VERBOSE = 1;
            NPM_LOGLEVEL = "notice";
            NPM_SILENT_FLAG = "";
        } else if (arg == "--verify") {
            VERIFY_INSTALL = 1;
        } else if (arg == "--no-prompt") {
            NO_PROMPT = 1;
        } else if (arg == "--help" || arg == "-h") {
            HELP = 1;
        } else if (arg == "--install-method" || arg == "--method") {
            if (i + 1 < argc) {
                INSTALL_METHOD = argv[++i];
            }
        } else if (arg == "--version") {
            if (i + 1 < argc) {
                OPENCLAW_VERSION = argv[++i];
            }
        } else if (arg == "--beta") {
            USE_BETA = 1;
        } else if (arg == "--npm") {
            INSTALL_METHOD = "npm";
        } else if (arg == "--git" || arg == "--github") {
            INSTALL_METHOD = "git";
        } else if (arg == "--git-dir" || arg == "--dir") {
            if (i + 1 < argc) {
                GIT_DIR = argv[++i];
            }
        } else if (arg == "--no-git-update") {
            GIT_UPDATE = 0;
        }
    }

    // Print usage if help requested
    if (HELP) {
        std::cout << "OpenClaw installer (macOS + Linux)" << std::endl;
        std::cout << std::endl;
        std::cout << "Usage:" << std::endl;
        std::cout << "  curl -fsSL --proto '=https' --tlsv1.2 https://openclaw.ai/install.sh | bash -s -- [options]" << std::endl;
        std::cout << std::endl;
        std::cout << "Options:" << std::endl;
        std::cout << "  --install-method, --method npm|git   Install via npm (default) or from a git checkout" << std::endl;
        std::cout << "  --npm                               Shortcut for --install-method npm" << std::endl;
        std::cout << "  --git, --github                     Shortcut for --install-method git" << std::endl;
        std::cout << "  --version <version|dist-tag|spec>    npm install target (default: latest; use \"main\" for GitHub main)" << std::endl;
        std::cout << "  --beta                               Use beta if available, else latest" << std::endl;
        std::cout << "  --git-dir, --dir <path>             Checkout directory (default: ~/openclaw)" << std::endl;
        std::cout << "  --no-git-update                      Skip git pull for existing checkout" << std::endl;
        std::cout << "  --no-onboard                          Skip onboarding (non-interactive)" << std::endl;
        std::cout << "  --no-prompt                           Disable prompts (required in CI/automation)" << std::endl;
        std::cout << "  --verify                              Run a post-install smoke verify" << std::endl;
        std::cout << "  --dry-run                             Print what would happen (no changes)" << std::endl;
        std::cout << "  --verbose                             Print debug output (set -x, npm verbose)" << std::endl;
        std::cout << "  --help, -h                            Show this help" << std::endl;
        return 0;
    }

    // Bootstrap gum
    bootstrap_gum_temp();
    print_installer_banner();
    print_gum_status();
    detect_os_or_die();

    // Detect OpenClaw checkout
    std::string detected_checkout = "";
    if (directory_exists("./openclaw") && file_exists("./openclaw/package.json")) {
        detected_checkout = "./openclaw";
    }

    // Determine install method
    if (INSTALL_METHOD.empty() && !detected_checkout.empty()) {
        if (NO_PROMPT == 1) {
            INSTALL_METHOD = "npm";
        } else {
            std::cout << "Detected OpenClaw checkout in: " << detected_checkout << std::endl;
            std::cout << "Choose install method:" << std::endl;
            std::cout << "  1) Update this checkout (git) and use it" << std::endl;
            std::cout << "  2) Install global via npm (migrate away from git)" << std::endl;
            std::cout << "Enter 1 or 2: ";
            std::string choice;
            std::cin >> choice;
            if (choice == "1") {
                INSTALL_METHOD = "git";
            } else if (choice == "2") {
                INSTALL_METHOD = "npm";
            } else {
                ui_error("no install method selected");
                return 1;
            }
        }
    }

    if (INSTALL_METHOD.empty()) {
        INSTALL_METHOD = "npm";
    }

    if (INSTALL_METHOD != "npm" && INSTALL_METHOD != "git") {
        ui_error("invalid --install-method: " + INSTALL_METHOD);
        return 1;
    }

    // Dry run
    if (DRY_RUN == 1) {
        ui_success("Dry run complete (no changes made)");
        return 0;
    }

    // Prepare environment
    int stage_current = 0;
    int stage_total = 3;
    
    ui_stage("Preparing environment", stage_current, stage_total);
    
    // Install Homebrew on macOS
    std::string OS = detect_os();
    if (OS == "macos") {
        if (exec("which brew").empty()) {
            ui_info("Homebrew not found, installing");
            std::string cmd = "curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh | bash";
            int result = system(cmd.c_str());
            if (result != 0) {
                ui_error("Failed to install Homebrew");
                return 1;
            }
            ui_success("Homebrew installed");
        }
    }

    // Install Node.js if needed
    if (!check_node_version()) {
        install_node();
    }

    ui_stage("Installing OpenClaw", stage_current, stage_total);

    // Install OpenClaw
    if (INSTALL_METHOD == "git") {
        install_openclaw_from_git(GIT_DIR);
    } else {
        // Install via npm
        std::string spec = "openclaw@" + OPENCLAW_VERSION;
        if (!install_openclaw_npm(spec)) {
            ui_warn("npm install failed; retrying");
            // Cleanup and retry
            std::string cleanup_cmd = "npm uninstall -g openclaw 2>/dev/null || true";
            system(cleanup_cmd.c_str());
            if (!install_openclaw_npm(spec)) {
                ui_error("npm install failed");
                return 1;
            }
        }
        
        // Create bin link
        std::string npm_root = exec("npm root -g");
        if (!npm_root.empty()) {
            std::string npm_bin = npm_root + "/../bin";
            std::string openclaw_path = npm_bin + "/openclaw";
            if (file_exists(npm_root + "/openclaw")) {
                std::string cmd = "ln -sf " + npm_root + "/openclaw/dist/entry.js " + openclaw_path;
                system(cmd.c_str());
                ui_info("Created openclaw bin link at " + openclaw_path);
            }
        }
        
        ui_success("OpenClaw installed");
    }

    // Finalize setup
    ui_stage("Finalizing setup", stage_current, stage_total);
    
    // Resolve OpenClaw binary
    std::string resolved_path = exec("which openclaw");
    if (resolved_path.empty()) {
        // Try npm global bin
        std::string npm_bin = exec("npm config get prefix") + "/bin";
        resolved_path = npm_bin + "/openclaw";
        if (!file_exists(resolved_path)) {
            resolved_path = fs::path(getenv("HOME")).string() + "/.local/bin/openclaw";
        }
    }
    OPENCLAW_BIN = resolved_path;

    // Show success message
    std::string installed_version = exec(OPENCLAW_BIN + " --version");
    if (!installed_version.empty()) {
        ui_celebrate("🦞 OpenClaw installed successfully (" + installed_version + ")!");
    } else {
        ui_celebrate("🦞 OpenClaw installed successfully!");
    }

    // Show footer links
    std::string faq_url = "https://docs.openclaw.ai/start/faq";
    if (!GUM.empty()) {
        std::cout << "Need help?" << std::endl;
        std::cout << "FAQ: " << faq_url << std::endl;
    } else {
        std::cout << std::endl;
        std::cout << INFO << "FAQ: " << faq_url << NC << std::endl;
    }

    return 0;
}
