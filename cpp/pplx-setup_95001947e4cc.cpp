// abstraction-provenance: {"artifact_sha256": "ae6921eec2e91d1442fafd0b2e0c14af2644b2711ec643ffa5a271ef7cad5809", "source_sha256": "d32ac11e0dc05ad59745834c2a59aec92d846417b8f7f07d0d21d66ae469c743", "target_language": "cpp"}
// pplx-setup.sh — portiert nach cpp
// Quelle: shell, OpenClaw@main:scripts/pplx-tools/pplx-setup.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <filesystem>
#include <cstdlib>
#include <stdexcept>
#include <memory>
#include <algorithm>
#include <sstream>

namespace fs = std::filesystem;

// Helper function to execute shell command and capture output
std::string exec(const std::string& cmd) {
    std::array<char, 128> buffer;
    std::string result;
    std::unique_ptr<FILE, decltype(&pclose)> pipe(popen(cmd.c_str(), "r"), pclose);
    if (!pipe) {
        throw std::runtime_error("popen() failed!");
    }
    while (fgets(buffer.data(), buffer.size(), pipe.get()) != nullptr) {
        result += buffer.data();
    }
    return result;
}

// Helper function to trim whitespace
std::string trim(const std::string& str) {
    size_t first = str.find_first_not_of(' ');
    if (first == std::string::npos)
        return "";
    size_t last = str.find_last_not_of(' ');
    return str.substr(first, (last - first + 1));
}

// Helper function to split string by delimiter
std::vector<std::string> split(const std::string& str, char delimiter) {
    std::vector<std::string> tokens;
    std::stringstream ss(str);
    std::string token;
    while (std::getline(ss, token, delimiter)) {
        tokens.push_back(token);
    }
    return tokens;
}

int main() {
    try {
        // One-time (idempotent): make sure the Perplexity VS Code extension daemon can
        // find a Chromium. The daemon uses its OWN bundled patchright, which pins a
        // specific chromium revision; install exactly that revision.

        // Get home directory
        const char* home_dir = std::getenv("HOME");
        if (!home_dir) {
            std::cerr << "Could not determine home directory" << std::endl;
            return 1;
        }

        // Find extension path
        std::string ext_pattern = std::string(home_dir) + "/.vscode-remote/extensions/nskha.perplexity-vscode-*/dist/node_modules/patchright";
        std::string find_cmd = "ls -d " + ext_pattern + " 2>/dev/null | sort -V | tail -1";
        
        std::string extpr_raw = exec(find_cmd);
        std::string EXTPR = trim(extpr_raw);
        
        if (EXTPR.empty()) {
            std::cout << "[setup] extension patchright not found — is the Perplexity extension installed?" << std::endl;
            return 0;
        }

        // Get expected path
        std::string node_cmd = "node -e \"const {chromium}=require('" + EXTPR + "');console.log(chromium.executablePath())\" 2>/dev/null";
        std::string exp_raw = exec(node_cmd);
        std::string EXP = trim(exp_raw);

        // Check if browser already exists
        if (!EXP.empty() && fs::exists(EXP) && fs::is_regular_file(EXP) && ::access(EXP.c_str(), X_OK) == 0) {
            std::cout << "[setup] daemon browser already present: " << EXP << std::endl;
            return 0;
        }

        std::cout << "[setup] installing matching chromium for the extension daemon (expected: " 
                  << (EXP.empty() ? "unknown" : EXP) << ")..." << std::endl;
                  
        // Install chromium
        std::string install_cmd = "node \"" + EXTPR + "/cli.js\" install chromium";
        int result = std::system(install_cmd.c_str());
        
        if (result != 0) {
            std::cerr << "Failed to install chromium" << std::endl;
            return 1;
        }
        
        std::cout << "[setup] done." << std::endl;
        
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }
    
    return 0;
}
