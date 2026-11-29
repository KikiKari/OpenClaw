// abstraction-provenance: {"artifact_sha256": "4bf972d3cc460f56e64df11431f0d6b860fcfc9dc58b0a21d1326fdad1a0433e", "source_sha256": "47064dbc7b32c01d57d42222f8cc3ac7caf9c8d82b98029dc5fc6ecb0d32f2c9", "target_language": "cpp"}
// collect_ist_gateway_a.sh — portiert nach cpp
// Quelle: shell, OpenClaw@gateway1:scripts/collect_ist_gateway_a.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>
#include <filesystem>
#include <chrono>
#include <ctime>
#include <iomanip>
#include <cstdlib>
#include <cstdio>
#include <memory>
#include <stdexcept>
#include <array>

namespace fs = std::filesystem;

// Helper function to execute shell commands and capture output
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

// Trim whitespace from string
std::string trim(const std::string& str) {
    size_t first = str.find_first_not_of(' ');
    if (first == std::string::npos) return "";
    size_t last = str.find_last_not_of(' ');
    return str.substr(first, (last - first + 1));
}

// Check if file exists
bool file_exists(const std::string& path) {
    return fs::exists(path) && fs::is_regular_file(path);
}

// Check if directory exists
bool dir_exists(const std::string& path) {
    return fs::exists(path) && fs::is_directory(path);
}

int main() {
    try {
        // Get environment variables
        const char* home_env = std::getenv("HOME");
        if (!home_env) {
            std::cerr << "Error: HOME environment variable not set." << std::endl;
            return 1;
        }
        std::string HOME(home_env);

        // Set base paths
        std::string BASE_DIR = HOME + "/.openclaw";
        std::string OUT_DIR = BASE_DIR + "/workspace/vscode";

        // Create output directory
        fs::create_directories(OUT_DIR);

        // Get current time
        auto now = std::chrono::system_clock::now();
        std::time_t now_time = std::chrono::system_clock::to_time_t(now);
        std::tm* utc_tm = std::gmtime(&now_time);
        std::tm* local_tm = std::localtime(&now_time);

        // Format timestamps
        std::ostringstream utc_ss, local_ss, ts_ss;
        utc_ss << std::put_time(utc_tm, "%Y-%m-%dT%H:%M:%SZ");
        local_ss << std::put_time(local_tm, "%Y-%m-%d %H:%M:%S %Z");
        ts_ss << std::put_time(local_tm, "%Y%m%d-%H%M%S");

        std::string NOW_UTC = utc_ss.str();
        std::string NOW_LOCAL = local_ss.str();
        std::string TS = ts_ss.str();

        // File paths
        std::string IST_FILE = OUT_DIR + "/IST-ZUSTAND_GATEWAY-A_NODE1.md";
        std::string INV_FILE = OUT_DIR + "/ARTEFAKT-INVENTAR_GATEWAY-A_NODE1.md";
        std::string CFG_FILE = OUT_DIR + "/OPENCLAW-CONFIG-SNAPSHOT_GATEWAY-A_NODE1.md";
        std::string ENV_FILE = OUT_DIR + "/ENV-STATUS_GATEWAY-A_NODE1.md";
        std::string RUN_FILE = OUT_DIR + "/RUN-" + TS + ".md";

        std::string OPENCLAW_JSON = BASE_DIR + "/openclaw.json";
        std::string ENV_DOT = BASE_DIR + "/.env";
        std::string ENV_SYSTEMD = BASE_DIR + "/gateway.systemd.env";
        std::string VSCODE_DIR = BASE_DIR + "/.vscode";

        // Get system information
        std::string HOSTNAME_FQDN, HOSTNAME_SHORT, ARCH, KERNEL, OS_PRETTY, IPV4_ALL, PUBLIC_IP, TAILSCALE_IP, OPENCLAW_VER, NODE_VER;

        try { HOSTNAME_FQDN = trim(exec("hostname -f")); } catch (...) { HOSTNAME_FQDN = exec("hostname"); }
        try { HOSTNAME_SHORT = trim(exec("hostname")); } catch (...) { HOSTNAME_SHORT = "unknown"; }
        try { ARCH = trim(exec("uname -m")); } catch (...) { ARCH = "unknown"; }
        try { KERNEL = trim(exec("uname -r")); } catch (...) { KERNEL = "unknown"; }

        try {
            OS_PRETTY = trim(exec("grep '^PRETTY_NAME=' /etc/os-release 2>/dev/null | cut -d= -f2- | tr -d '\"'"));
        } catch (...) {
            OS_PRETTY = "";
        }

        try { IPV4_ALL = trim(exec("hostname -I 2>/dev/null | xargs")); } catch (...) { IPV4_ALL = ""; }
        try { PUBLIC_IP = trim(exec("curl -4 -s --max-time 4 ifconfig.me 2>/dev/null")); } catch (...) { PUBLIC_IP = ""; }
        try { TAILSCALE_IP = trim(exec("tailscale ip -4 2>/dev/null | head -n1")); } catch (...) { TAILSCALE_IP = ""; }
        try { OPENCLAW_VER = trim(exec("openclaw --version 2>/dev/null")); } catch (...) { OPENCLAW_VER = ""; }
        try { NODE_VER = trim(exec("node -v 2>/dev/null")); } catch (...) { NODE_VER = ""; }

        if (PUBLIC_IP.empty()) PUBLIC_IP = "(nicht ermittelt)";
        if (TAILSCALE_IP.empty()) TAILSCALE_IP = "(nicht ermittelt)";
        if (OPENCLAW_VER.empty()) OPENCLAW_VER = "(nicht ermittelt)";
        if (NODE_VER.empty()) NODE_VER = "(nicht ermittelt)";

        // Write IST file
        {
            std::ofstream ist_file(IST_FILE);
            ist_file << "# IST-Zustand: Gateway A / Node 1\n\n";
            ist_file << "Stand (lokal): " << NOW_LOCAL << "  \n";
            ist_file << "Stand (UTC): " << NOW_UTC << "\n\n";
            ist_file << "## 1) Identitaet & System\n\n";
            ist_file << "- Gateway: **A**\n";
            ist_file << "- Node: **1**\n";
            ist_file << "- Hostname (short): `" << HOSTNAME_SHORT << "`\n";
            ist_file << "- Hostname (FQDN): `" << HOSTNAME_FQDN << "`\n";
            ist_file << "- Architektur: `" << ARCH << "`\n";
            ist_file << "- Kernel: `" << KERNEL << "`\n";
            ist_file << "- OS: `" << OS_PRETTY << "`\n";
            ist_file << "- IPv4 (lokal): `" << IPV4_ALL << "`\n";
            ist_file << "- Public IPv4: `" << PUBLIC_IP << "`\n";
            ist_file << "- Tailscale IPv4: `" << TAILSCALE_IP << "`\n";
            ist_file << "- OpenClaw Version: `" << OPENCLAW_VER << "`\n";
            ist_file << "- Node.js Version: `" << NODE_VER << "`\n\n";
            ist_file << "## 2) Arbeitsverzeichnisse\n\n";
            ist_file << "- Basis: `" << BASE_DIR << "`\n";
            ist_file << "- Funktionell VSCode: `" << VSCODE_DIR << "`\n";
            ist_file << "- Workspace Doku: `" << OUT_DIR << "`\n\n";
            ist_file << "## 3) Kernartefakte (Existenz)\n\n";
            ist_file << "- `" << OPENCLAW_JSON << "`: " << (file_exists(OPENCLAW_JSON) ? "vorhanden" : "fehlt") << "\n";
            ist_file << "- `" << ENV_DOT << "`: " << (file_exists(ENV_DOT) ? "vorhanden" : "fehlt") << "\n";
            ist_file << "- `" << ENV_SYSTEMD << "`: " << (file_exists(ENV_SYSTEMD) ? "vorhanden" : "fehlt") << "\n";
            ist_file << "- `" << BASE_DIR << "/plugins/installs.json`: " << (file_exists(BASE_DIR + "/plugins/installs.json") ? "vorhanden" : "fehlt") << "\n";
            ist_file << "- `" << BASE_DIR << "/plugin-skills`: " << (dir_exists(BASE_DIR + "/plugin-skills") ? "vorhanden" : "fehlt") << "\n";
        }

        // Write inventory file
        {
            std::ofstream inv_file(INV_FILE);
            inv_file << "# Artefakt-Inventar: Gateway A / Node 1\n\n";
            inv_file << "Stand: " << NOW_LOCAL << "\n\n";
            inv_file << "## Top-Level in ~/.openclaw\n\n";
            inv_file << "```text\n";
            
            try {
                for (const auto& entry : fs::directory_iterator(BASE_DIR)) {
                    inv_file << entry.path().filename().string() << "\n";
                }
            } catch (...) {
                inv_file << "(konnte nicht lesen)\n";
            }
            
            inv_file << "```\n\n";
            inv_file << "## ~/.openclaw/.vscode\n\n";
            inv_file << "```text\n";
            
            if (dir_exists(VSCODE_DIR)) {
                try {
                    for (const auto& entry : fs::directory_iterator(VSCODE_DIR)) {
                        inv_file << entry.path().filename().string() << "\n";
                    }
                } catch (...) {
                    inv_file << "(konnte nicht lesen)\n";
                }
            } else {
                inv_file << "(nicht vorhanden)\n";
            }
            
            inv_file << "```\n\n";
            inv_file << "## plugin-skills/\n\n";
            inv_file << "```text\n";
            
            if (dir_exists(BASE_DIR + "/plugin-skills")) {
                try {
                    for (const auto& entry : fs::directory_iterator(BASE_DIR + "/plugin-skills")) {
                        inv_file << entry.path().filename().string() << "\n";
                    }
                } catch (...) {
                    inv_file << "(konnte nicht lesen)\n";
                }
            } else {
                inv_file << "(nicht vorhanden)\n";
            }
            
            inv_file << "```\n\n";
            inv_file << "## openclaw.json Backups\n\n";
            inv_file << "```text\n";
            
            try {
                bool found = false;
                for (const auto& entry : fs::directory_iterator(BASE_DIR)) {
                    if (entry.path().string().find("openclaw.json.bak") != std::string::npos) {
                        inv_file << entry.path().filename().string() << "\n";
                        found = true;
                    }
                }
                if (!found) {
                    inv_file << "(keine gefunden)\n";
                }
            } catch (...) {
                inv_file << "(konnte nicht lesen)\n";
            }
            
            inv_file << "```\n";
        }

        // Write config snapshot file
        {
            std::ofstream cfg_file(CFG_FILE);
            cfg_file << "# OpenClaw Config Snapshot: Gateway A / Node 1\n\n";
            cfg_file << "Stand: " << NOW_LOCAL << "\n\n";
            cfg_file << "## Schluesselpositionen (grep)\n\n";
            cfg_file << "```text\n";
            
            if (file_exists(OPENCLAW_JSON)) {
                try {
                    std::string grep_cmd = "grep -nE '\"gateway\"|\\\"session\\\"|\\\"dmScope\\\"|\\\"auth\\\"|\\\"secrets\\\"|\\\"tools\\\"|\\\"plugins\\\"|\\\"profile\\\"|\\\"alsoAllow\\\"|\\\"denyCommands\\\"' " + OPENCLAW_JSON + " 2>/dev/null";
                    std::string grep_result = exec(grep_cmd);
                    cfg_file << grep_result;
                } catch (...) {
                    cfg_file << "(konnte nicht lesen)\n";
                }
            } else {
                cfg_file << "openclaw.json fehlt\n";
            }
            
            cfg_file << "```\n\n";
            cfg_file << "## Ausschnitt gateway/session/auth\n\n";
            cfg_file << "```json\n";
            
            if (file_exists(OPENCLAW_JSON)) {
                try {
                    std::ifstream json_file(OPENCLAW_JSON);
                    std::string line;
                    int line_num = 0;
                    while (std::getline(json_file, line) && line_num < 780) {
                        line_num++;
                        if (line_num >= 580) {
                            cfg_file << line << "\n";
                        }
                    }
                } catch (...) {
                    cfg_file << "{ \"error\": \"konnte nicht lesen\" }\n";
                }
            } else {
                cfg_file << "{ \"error\": \"openclaw.json fehlt\" }\n";
            }
            
            cfg_file << "```\n";
        }

        // Write env status file
        {
            std::ofstream env_file(ENV_FILE);
            env_file << "# ENV-Status: Gateway A / Node 1\n\n";
            env_file << "Stand: " << NOW_LOCAL << "\n\n";
            env_file << "## Dateien\n\n";
            env_file << "```text\n";
            
            try {
                if (file_exists(ENV_DOT)) {
                    env_file << fs::last_write_time(ENV_DOT) << " " << ENV_DOT << "\n";
                }
                if (file_exists(ENV_SYSTEMD)) {
                    env_file << fs::last_write_time(ENV_SYSTEMD) << " " << ENV_SYSTEMD << "\n";
                }
            } catch (...) {
                // Ignore errors
            }
            
            env_file << "```\n\n";
            env_file << "## .env (vollstaendig)\n\n";
            env_file << "```dotenv\n";
            
            if (file_exists(ENV_DOT)) {
                std::ifstream dot_file(ENV_DOT);
                std::string line;
                while (std::getline(dot_file, line)) {
                    env_file << line << "\n";
                }
            } else {
                env_file << "# .env fehlt\n";
            }
            
            env_file << "```\n\n";
            env_file << "## gateway.systemd.env (vollstaendig)\n\n";
            env_file << "```dotenv\n";
            
            if (file_exists(ENV_SYSTEMD)) {
                std::ifstream systemd_file(ENV_SYSTEMD);
                std::string line;
                while (std::getline(systemd_file, line)) {
                    env_file << line << "\n";
                }
            } else {
                env_file << "# gateway.systemd.env fehlt\n";
            }
            
            env_file << "```\n";
        }

        // Write run file
        {
            std::ofstream run_file(RUN_FILE);
            run_file << "# Laufprotokoll Gateway A / Node 1\n\n";
            run_file << "- Zeit (lokal): " << NOW_LOCAL << "\n";
            run_file << "- Zeit (UTC): " << NOW_UTC << "\n";
            run_file << "- Script: collect_ist_gateway_a.cpp\n\n";
            run_file << "## Erzeugte Dateien\n\n";
            run_file << "- " << fs::path(IST_FILE).filename().string() << "\n";
            run_file << "- " << fs::path(INV_FILE).filename().string() << "\n";
            run_file << "- " << fs::path(CFG_FILE).filename().string() << "\n";
            run_file << "- " << fs::path(ENV_FILE).filename().string() << "\n";
        }

        // Print success message
        std::cout << "OK: IST-Zustand erfasst.\n";
        try {
            for (const auto& entry : fs::directory_iterator(OUT_DIR)) {
                std::cout << "- " << entry.path().filename().string() << "\n";
            }
        } catch (...) {
            std::cout << "(konnte nicht auflisten)\n";
        }

    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }

    return 0;
}
