// abstraction-provenance: {"artifact_sha256": "bf177f85db1196ad57cbb3e8353f5c6dafd63e3dfd302fe753a2d28198bd8ba0", "source_sha256": "47740d82dac30833751ad7e0c569c7c084b01b1468243a6aebaf3f4a526f0a93", "target_language": "cpp"}
// pplx-refresh.sh — portiert nach cpp
// Quelle: shell, OpenClaw@main:scripts/pplx-tools/pplx-refresh.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>
#include <filesystem>
#include <cstdlib>
#include <cstdio>
#include <memory>
#include <stdexcept>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/types.h>

namespace fs = std::filesystem;

// Helper function to execute a command and return its output
std::string exec(const char* cmd) {
    std::array<char, 128> buffer;
    std::string result;
    std::unique_ptr<FILE, decltype(&pclose)> pipe(popen(cmd, "r"), pclose);
    if (!pipe) {
        throw std::runtime_error("popen() failed!");
    }
    while (fgets(buffer.data(), buffer.size(), pipe.get()) != nullptr) {
        result += buffer.data();
    }
    return result;
}

// Helper function to check if file exists and is not empty
bool file_exists_and_not_empty(const std::string& path) {
    struct stat buffer;
    return (stat(path.c_str(), &buffer) == 0) && (buffer.st_size > 0);
}

// Helper function to trim whitespace from both ends of a string
std::string trim(const std::string& str) {
    const auto strBegin = str.find_first_not_of(" \t\n\r");
    if (strBegin == std::string::npos)
        return ""; // no content

    const auto strEnd = str.find_last_not_of(" \t\n\r");
    const auto strRange = strEnd - strBegin + 1;

    return str.substr(strBegin, strRange);
}

int main(int argc, char *argv[]) {
    // Set environment variables with defaults if not present
    std::string home_dir = getenv("HOME") ? getenv("HOME") : "";
    std::string cfg_dir = getenv("PERPLEXITY_CONFIG_DIR") ? getenv("PERPLEXITY_CONFIG_DIR") : (home_dir + "/.perplexity-mcp");
    std::string profile = getenv("PERPLEXITY_PROFILE") ? getenv("PERPLEXITY_PROFILE") : "codespace";
    
    std::string cookie_file = (argc > 1) ? argv[1] : (home_dir + "/pplx-cookies.txt");

    if (!file_exists_and_not_empty(cookie_file)) {
        std::cerr << "✗ Cookie file empty/missing: " << cookie_file << std::endl;
        std::cerr << "  Export __Secure-next-auth.session-token from your local browser" << std::endl;
        std::cerr << "  (DevTools → Application → Cookies → www.perplexity.ai) into that file." << std::endl;
        return 1;
    }

    // Get script directory
    fs::path script_path(argv[0]);
    fs::path here = fs::absolute(script_path.parent_path());

    // 1. ensure the extension daemon has a usable browser (idempotent)
    std::string setup_script = here / "pplx-setup.sh";
    int ret = system((setup_script).c_str());
    if (ret != 0) {
        std::cerr << "✗ Failed to run pplx-setup.sh" << std::endl;
        return 1;
    }

    // 2. daemon pid + vault passphrase
    std::string lock_file = cfg_dir + "/daemon.lock";
    if (!fs::exists(lock_file)) {
        std::cerr << "✗ no daemon.lock at " << lock_file << " — is the extension running?" << std::endl;
        return 1;
    }

    std::ifstream lock_stream(lock_file);
    if (!lock_stream.is_open()) {
        std::cerr << "✗ Cannot open lock file: " << lock_file << std::endl;
        return 1;
    }

    std::string line;
    std::getline(lock_stream, line);
    lock_stream.close();

    // Parse JSON manually for PID (assuming simple format like {"pid":1234})
    size_t pos = line.find("\"pid\":");
    if (pos == std::string::npos) {
        std::cerr << "✗ Could not find pid in lock file" << std::endl;
        return 1;
    }
    std::string pid_str = line.substr(pos + 6);
    pid_str.erase(pid_str.find_first_of(",}")); // Remove trailing comma or closing brace
    int pid = std::stoi(pid_str);

    // Check process existence
    std::ostringstream ps_cmd;
    ps_cmd << "ps -p " << pid << " -o pid= 2>/dev/null";
    std::string ps_output = exec(ps_cmd.str().c_str());
    if (trim(ps_output).empty()) {
        std::cerr << "✗ daemon pid " << pid << " not running" << std::endl;
        return 1;
    }

    // Read passphrase from environ
    std::ostringstream env_cmd;
    env_cmd << "tr '\\0' '\\n' < \"/proc/" << pid << "/environ\" | sed -n 's/^PERPLEXITY_VAULT_PASSPHRASE=//p'";
    std::string pass = exec(env_cmd.str().c_str());
    pass = trim(pass);
    if (pass.empty()) {
        std::cerr << "✗ no PERPLEXITY_VAULT_PASSPHRASE in daemon env" << std::endl;
        return 1;
    }

    // 3. locate the perplexity-user-mcp dist
    std::string npm_cache = home_dir + "/.npm/_npx";
    std::string dist;
    try {
        for (const auto & entry : fs::recursive_directory_iterator(npm_cache)) {
            if (entry.is_directory() && entry.path().string().find("perplexity-user-mcp/dist") != std::string::npos) {
                dist = entry.path().string();
                break;
            }
        }
    } catch (...) {
        // Ignore errors during search
    }

    if (dist.empty()) {
        // Try installing via npx
        system("npx -y perplexity-user-mcp --version >/dev/null 2>&1 || true");
        try {
            for (const auto & entry : fs::recursive_directory_iterator(npm_cache)) {
                if (entry.is_directory() && entry.path().string().find("perplexity-user-mcp/dist") != std::string::npos) {
                    dist = entry.path().string();
                    break;
                }
            }
        } catch (...) {
            // Ignore errors during second search
        }
    }

    // 4. inject
    std::string inject_script = here / "pplx-inject.mjs";
    setenv("PERPLEXITY_VAULT_PASSPHRASE", pass.c_str(), 1);
    setenv("PERPLEXITY_CONFIG_DIR", cfg_dir.c_str(), 1);
    setenv("PERPLEXITY_PROFILE", profile.c_str(), 1);
    if (!dist.empty()) {
        setenv("PPLX_DIST", dist.c_str(), 1);
    }

    std::ostringstream inject_cmd;
    inject_cmd << "node \"" << inject_script << "\" \"" << cookie_file << "\"";
    ret = system(inject_cmd.str().c_str());
    if (ret != 0) {
        std::cerr << "✗ Injection failed" << std::endl;
        return 1;
    }

    // 5. trigger daemon reinit
    std::string reinit_file = cfg_dir + "/profiles/" + profile + "/.reinit";
    fs::create_directories(fs::path(reinit_file).parent_path());
    std::ofstream reinit_stream(reinit_file);
    if (reinit_stream.is_open()) {
        reinit_stream << std::time(nullptr) << std::endl;
        reinit_stream.close();
    } else {
        std::cerr << "✗ Could not write to .reinit file" << std::endl;
        return 1;
    }
    std::cout << "→ reinit triggered, waiting for daemon..." << std::endl;

    // 6. verify
    std::string stat_file = cfg_dir + "/profiles/" + profile + "/daemon-status.json";
    for (int i = 1; i <= 20; ++i) {
        sleep(1.5);
        std::ifstream stat_stream(stat_file);
        if (!stat_stream.is_open()) continue;

        std::ostringstream stat_content;
        stat_content << stat_stream.rdbuf();
        std::string content = stat_content.str();

        // Simple parsing for authenticated field
        size_t auth_pos = content.find("\"authenticated\"");
        if (auth_pos != std::string::npos) {
            size_t colon_pos = content.find(":", auth_pos);
            if (colon_pos != std::string::npos) {
                size_t val_start = content.find_first_not_of(" \t\n\r", colon_pos + 1);
                if (val_start != std::string::npos && content[val_start] == 't') { // true
                    // Also get tier
                    size_t tier_pos = content.find("\"tier\"");
                    std::string tier = "unknown";
                    if (tier_pos != std::string::npos) {
                        size_t tier_colon = content.find(":", tier_pos);
                        if (tier_colon != std::string::npos) {
                            size_t tier_val_start = content.find_first_not_of(" \t\n\r\"", tier_colon + 1);
                            if (tier_val_start != std::string::npos) {
                                size_t tier_end = content.find_first_of("\"", tier_val_start);
                                tier = content.substr(tier_val_start, tier_end - tier_val_start);
                            }
                        }
                    }
                    std::cout << "✅ authenticated — tier: " << tier << std::endl;
                    return 0;
                }
            }
        }
    }

    std::cerr << "⚠️  not authenticated yet. Check: tail -20 " << cfg_dir << "/daemon.log" << std::endl;
    return 1;
}
