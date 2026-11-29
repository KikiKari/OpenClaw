// abstraction-provenance: {"artifact_sha256": "ef1284324655cb81c52da501ad6b0f4c8f9bb3a83367cfeb72820362aadd7b23", "source_sha256": "da890cc26fb848b78b6a85373d6cfa4e08f6e7c2002921e1c0247960b8b361d7", "target_language": "cpp"}
// collect_ist_gateway_b.sh — portiert nach cpp
// Quelle: shell, OpenClaw@gateway2:scripts/collect_ist_gateway_b.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>
#include <filesystem>
#include <ctime>
#include <iomanip>
#include <cstdlib>
#include <cstdio>
#include <memory>
#include <stdexcept>

namespace fs = std::filesystem;

// Helper function to execute command and get output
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

// Trim whitespace from end of string
void trim(std::string &s) {
    s.erase(s.find_last_not_of(" \n\r\t")+1);
}

// Get current time formatted
std::string getCurrentTimeUTC() {
    auto t = std::time(nullptr);
    auto tm = *std::gmtime(&t);
    std::ostringstream oss;
    oss << std::put_time(&tm, "%Y-%m-%dT%H:%M:%SZ");
    return oss.str();
}

std::string getCurrentTimeLocal() {
    auto t = std::time(nullptr);
    auto tm = *std::localtime(&t);
    std::ostringstream oss;
    oss << std::put_time(&tm, "%Y-%m-%d %H:%M:%S %Z");
    return oss.str();
}

std::string getTimestamp() {
    auto t = std::time(nullptr);
    auto tm = *std::localtime(&t);
    std::ostringstream oss;
    oss << std::put_time(&tm, "%Y%m%d-%H%M%S");
    return oss.str();
}

// Check if file exists
bool fileExists(const std::string& path) {
    return fs::exists(path) && fs::is_regular_file(path);
}

// Check if directory exists
bool dirExists(const std::string& path) {
    return fs::exists(path) && fs::is_directory(path);
}

// Read file content
std::string readFile(const std::string& path) {
    std::ifstream file(path);
    std::stringstream buffer;
    buffer << file.rdbuf();
    return buffer.str();
}

// Execute command safely with fallback
std::string safeExec(const std::string& cmd, const std::string& fallback = "(nicht ermittelt)") {
    try {
        std::string result = exec(cmd.c_str());
        trim(result);
        if (result.empty()) {
            return fallback;
        }
        return result;
    } catch (...) {
        return fallback;
    }
}

int main() {
    // Environment variables
    const char* homeDir = std::getenv("HOME");
    if (!homeDir) {
        std::cerr << "HOME environment variable not set!" << std::endl;
        return 1;
    }

    std::string BASE_DIR = std::string(homeDir) + "/.openclaw";
    std::string OUT_DIR = BASE_DIR + "/workspace/vscode";
    
    std::string NOW_UTC = getCurrentTimeUTC();
    std::string NOW_LOCAL = getCurrentTimeLocal();
    std::string TS = getTimestamp();

    // Create output directory
    fs::create_directories(OUT_DIR);

    // File paths
    std::string IST_FILE = OUT_DIR + "/IST-ZUSTAND_GATEWAY-B_NODE7.md";
    std::string INV_FILE = OUT_DIR + "/ARTEFAKT-INVENTAR_GATEWAY-B_NODE7.md";
    std::string CFG_FILE = OUT_DIR + "/OPENCLAW-CONFIG-SNAPSHOT_GATEWAY-B_NODE7.md";
    std::string ENV_FILE = OUT_DIR + "/ENV-STATUS_GATEWAY-B_NODE7.md";
    std::string RUN_FILE = OUT_DIR + "/RUN-" + TS + ".md";

    std::string OPENCLAW_JSON = BASE_DIR + "/openclaw.json";
    std::string ENV_DOT = BASE_DIR + "/.env";
    std::string ENV_SYSTEMD = BASE_DIR + "/gateway.systemd.env";
    std::string VSCODE_DIR = BASE_DIR + "/.vscode";

    // System information
    std::string HOSTNAME_FQDN = safeExec("hostname -f 2>/dev/null", "");
    if (HOSTNAME_FQDN == "") {
        HOSTNAME_FQDN = safeExec("hostname", "");
    }
    std::string HOSTNAME_SHORT = safeExec("hostname", "");
    std::string ARCH = safeExec("uname -m", "");
    std::string KERNEL = safeExec("uname -r", "");
    std::string OS_PRETTY = safeExec("grep '^PRETTY_NAME=' /etc/os-release 2>/dev/null | cut -d= -f2- | tr -d '\"'", "");
    std::string IPV4_ALL = safeExec("hostname -I 2>/dev/null", "");
    trim(IPV4_ALL);
    std::string PUBLIC_IP = safeExec("curl -4 -s --max-time 4 ifconfig.me 2>/dev/null", "(nicht ermittelt)");
    std::string TAILSCALE_IP = safeExec("tailscale ip -4 2>/dev/null | head -n1", "(nicht ermittelt)");
    std::string OPENCLAW_VER = safeExec("openclaw --version 2>/dev/null", "(nicht ermittelt)");
    std::string NODE_VER = safeExec("node -v 2>/dev/null", "(nicht ermittelt)");

    // Ensure values are not empty
    if (PUBLIC_IP.empty()) PUBLIC_IP = "(nicht ermittelt)";
    if (TAILSCALE_IP.empty()) TAILSCALE_IP = "(nicht ermittelt)";
    if (OPENCLAW_VER.empty()) OPENCLAW_VER = "(nicht ermittelt)";
    if (NODE_VER.empty()) NODE_VER = "(nicht ermittelt)";

    // Write IST file
    {
        std::ofstream file(IST_FILE);
        file << "# IST-Zustand: Gateway B / Node 7\n\n";
        file << "Stand (lokal): " << NOW_LOCAL << "  \n";
        file << "Stand (UTC): " << NOW_UTC << "\n\n";
        file << "## 1) Identität & System\n\n";
        file << "- Gateway: **B**\n";
        file << "- Node: **7**\n";
        file << "- Hostname (short): `" << HOSTNAME_SHORT << "`\n";
        file << "- Hostname (FQDN): `" << HOSTNAME_FQDN << "`\n";
        file << "- Architektur: `" << ARCH << "`\n";
        file << "- Kernel: `" << KERNEL << "`\n";
        file << "- OS: `" << OS_PRETTY << "`\n";
        file << "- IPv4 (lokal): `" << IPV4_ALL << "`\n";
        file << "- Public IPv4: `" << PUBLIC_IP << "`\n";
        file << "- Tailscale IPv4: `" << TAILSCALE_IP << "`\n";
        file << "- OpenClaw Version: `" << OPENCLAW_VER << "`\n";
        file << "- Node.js Version: `" << NODE_VER << "`\n\n";
        file << "## 2) Arbeitsverzeichnisse\n\n";
        file << "- Basis: `" << BASE_DIR << "`\n";
        file << "- Funktionell VSCode: `" << VSCODE_DIR << "`\n";
        file << "- Workspace Doku: `" << OUT_DIR << "`\n\n";
        file << "## 3) Kernartefakte (Existenz)\n\n";
        file << "- `" << OPENCLAW_JSON << "`: " << (fileExists(OPENCLAW_JSON) ? "vorhanden" : "fehlt") << "\n";
        file << "- `" << ENV_DOT << "`: " << (fileExists(ENV_DOT) ? "vorhanden" : "fehlt") << "\n";
        file << "- `" << ENV_SYSTEMD << "`: " << (fileExists(ENV_SYSTEMD) ? "vorhanden" : "fehlt") << "\n";
        file << "- `" << BASE_DIR << "/plugins/installs.json`: " << (fileExists(BASE_DIR + "/plugins/installs.json") ? "vorhanden" : "fehlt") << "\n";
        file << "- `" << BASE_DIR << "/plugin-skills`: " << (dirExists(BASE_DIR + "/plugin-skills") ? "vorhanden" : "fehlt") << "\n\n";
        file << "## 4) Hinweis\n\n";
        file << "Diese Datei wird bei jedem Lauf neu geschrieben.\n";
        file << "Zusätzlich wird ein Laufprotokoll als `RUN-*.md` erzeugt.\n";
    }

    // Write Inventory file
    {
        std::ofstream file(INV_FILE);
        file << "# Artefakt-Inventar: Gateway B / Node 7\n\n";
        file << "Stand: " << NOW_LOCAL << "\n\n";
        file << "## Top-Level in ~/.openclaw\n\n";
        file << "```text\n";
        
        try {
            for (const auto& entry : fs::directory_iterator(BASE_DIR)) {
                file << entry.path().filename().string() << "\n";
            }
        } catch (...) {
            file << "(nicht ermittelt)\n";
        }
        
        file << "```\n\n";
        file << "## ~/.openclaw/.vscode\n\n";
        file << "```text\n";
        
        if (dirExists(VSCODE_DIR)) {
            try {
                std::string cmd = "ls -la \"" + VSCODE_DIR + "\"";
                file << safeExec(cmd.c_str(), "") << "\n";
            } catch (...) {
                file << "(nicht ermittelt)\n";
            }
        } else {
            file << "(nicht vorhanden)\n";
        }
        
        file << "```\n\n";
        file << "## plugin-skills/\n\n";
        file << "```text\n";
        
        if (dirExists(BASE_DIR + "/plugin-skills")) {
            try {
                for (const auto& entry : fs::directory_iterator(BASE_DIR + "/plugin-skills")) {
                    file << entry.path().filename().string() << "\n";
                }
            } catch (...) {
                file << "(nicht ermittelt)\n";
            }
        } else {
            file << "(nicht vorhanden)\n";
        }
        
        file << "```\n\n";
        file << "## openclaw.json Backups\n\n";
        file << "```text\n";
        
        try {
            std::string pattern = BASE_DIR + "/openclaw.json.bak*";
            std::string cmd = "ls -1 \"" + BASE_DIR + "\"/openclaw.json.bak* 2>/dev/null";
            std::string result = safeExec(cmd.c_str(), "");
            if (!result.empty()) {
                file << result;
            } else {
                file << "(keine gefunden)\n";
            }
        } catch (...) {
            file << "(keine gefunden)\n";
        }
        
        file << "```\n";
    }

    // Write Config file
    {
        std::ofstream file(CFG_FILE);
        file << "# OpenClaw Config Snapshot: Gateway B / Node 7\n\n";
        file << "Stand: " << NOW_LOCAL << "\n\n";
        file << "## Schlüsselpositionen (grep)\n\n";
        file << "```text\n";
        
        if (fileExists(OPENCLAW_JSON)) {
            std::string cmd = "grep -nE '\"gateway\"|\\\"session\\\"|\\\"dmScope\\\"|\\\"auth\\\"|\\\"secrets\\\"|\\\"tools\\\"|\\\"plugins\\\"|\\\"profile\\\"|\\\"alsoAllow\\\"|\\\"denyCommands\\\"' \"" + OPENCLAW_JSON + "\"";
            std::string result = safeExec(cmd.c_str(), "");
            file << result;
        } else {
            file << "openclaw.json fehlt\n";
        }
        
        file << "```\n\n";
        file << "## Ausschnitt gateway/session/auth (ungefiltert, betriebsnah)\n\n";
        file << "```json\n";
        
        if (fileExists(OPENCLAW_JSON)) {
            std::string cmd = "sed -n '580,780p' \"" + OPENCLAW_JSON + "\"";
            std::string result = safeExec(cmd.c_str(), "");
            file << result;
        } else {
            file << "{ \"error\": \"openclaw.json fehlt\" }\n";
        }
        
        file << "```\n";
    }

    // Write ENV file
    {
        std::ofstream file(ENV_FILE);
        file << "# ENV-Status: Gateway B / Node 7\n\n";
        file << "Stand: " << NOW_LOCAL << "\n\n";
        file << "## Dateien\n\n";
        file << "```text\n";
        
        std::string cmd = "ls -la \"" + ENV_DOT + "\" \"" + ENV_SYSTEMD + "\" 2>/dev/null";
        std::string result = safeExec(cmd.c_str(), "");
        file << result << "\n";
        
        file << "```\n\n";
        file << "## .env (vollständig, ungefiltert)\n\n";
        file << "```dotenv\n";
        
        if (fileExists(ENV_DOT)) {
            file << readFile(ENV_DOT);
        } else {
            file << "# .env fehlt\n";
        }
        
        file << "```\n\n";
        file << "## gateway.systemd.env (vollständig, ungefiltert)\n\n";
        file << "```dotenv\n";
        
        if (fileExists(ENV_SYSTEMD)) {
            file << readFile(ENV_SYSTEMD);
        } else {
            file << "# gateway.systemd.env fehlt\n";
        }
        
        file << "```\n";
    }

    // Write RUN file
    {
        std::ofstream file(RUN_FILE);
        file << "# Laufprotokoll Gateway B / Node 7\n\n";
        file << "- Zeit (lokal): " << NOW_LOCAL << "\n";
        file << "- Zeit (UTC): " << NOW_UTC << "\n";
        file << "- Script: collect_ist_gateway_b.cpp\n\n"; // Note: In original it would be the script path
        file << "## Erzeugte Dateien\n\n";
        file << "- " << fs::path(IST_FILE).filename().string() << "\n";
        file << "- " << fs::path(INV_FILE).filename().string() << "\n";
        file << "- " << fs::path(CFG_FILE).filename().string() << "\n";
        file << "- " << fs::path(ENV_FILE).filename().string() << "\n\n";
    }

    // Output completion message
    std::cout << "OK: IST-Zustand erfasst.\n";
    std::cout << "Ausgabeordner: " << OUT_DIR << "\n";
    std::cout << "Dateien:\n";
    
    try {
        for (const auto& entry : fs::directory_iterator(OUT_DIR)) {
            std::cout << "- " << entry.path().filename().string() << "\n";
        }
    } catch (...) {
        std::cout << "- (nicht ermittelt)\n";
    }

    return 0;
}
