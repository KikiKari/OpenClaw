// abstraction-provenance: {"artifact_sha256": "c27f70c5cb95e624a353e28ad8c826ef1f4b13e7144c326ebfe363a46d766eda", "source_sha256": "38390e5c16266050829f3193f79ca05d8ec898095dc834f407431d87ecfadeb8", "target_language": "cpp"}
// server-maintenance.sh — portiert nach cpp
// Quelle: shell, OpenClaw@gateway1:scripts/server-maintenance.sh
// auch in: OpenClaw@gateway2:scripts/server-maintenance.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <cstdlib>
#include <sstream>
#include <vector>
#include <map>
#include <regex>
#include <chrono>
#include <iomanip>
#include <unistd.h>
#include <sys/utsname.h>

// Server Maintenance Script
// RAM: 8GB, Uhr: Europe/Berlin

const std::string LOG_FILE = "/var/log/server-maintenance.log";
const int RAM_TOTAL_MB = 8192; // 8GB in MB

// Farben für Terminal
const std::string RED = "\033[0;31m";
const std::string GREEN = "\033[0;32m";
const std::string YELLOW = "\033[1;33m";
const std::string NC = "\033[0m";

std::string get_current_datetime() {
    auto now = std::chrono::system_clock::now();
    auto time_t = std::chrono::system_clock::to_time_t(now);
    std::stringstream ss;
    ss << std::put_time(std::localtime(&time_t), "%Y-%m-%d %H:%M:%S");
    return ss.str();
}

std::string get_hostname() {
    struct utsname u;
    uname(&u);
    return std::string(u.nodename);
}

void log_message(const std::string& msg) {
    std::ofstream log(LOG_FILE, std::ios_base::app);
    if (log.is_open()) {
        log << msg << std::endl;
        log.close();
    }
    std::cout << msg << std::endl;
}

std::string exec(const char* cmd) {
    std::array<char, 128> buffer;
    std::string result;
    std::unique_ptr<FILE, decltype(&pclose)> pipe(popen(cmd, "r"), pclose);
    if (!pipe) {
        return "popen failed!";
    }
    while (fgets(buffer.data(), buffer.size(), pipe.get()) != nullptr) {
        result += buffer.data();
    }
    return result;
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

void check_updates() {
    std::string date = get_current_datetime();
    log_message("[" + date + "] Checking for updates...");
    
    std::string update_output = exec("apt update -qq 2>&1");
    std::istringstream stream(update_output);
    std::string line;
    std::vector<std::string> lines;
    while (std::getline(stream, line)) {
        lines.push_back(line);
    }
    int start = lines.size() > 5 ? lines.size() - 5 : 0;
    for (int i = start; i < lines.size(); ++i) {
        log_message(lines[i]);
    }

    std::string upgradable_output = exec("apt list --upgradable 2>/dev/null");
    int update_count = 0;
    std::istringstream upg_stream(upgradable_output);
    while (std::getline(upg_stream, line)) {
        if (line.find("Listing...") == std::string::npos && !line.empty()) {
            update_count++;
        }
    }

    if (update_count > 0) {
        log_message("[" + date + "] ⚠️ " + std::to_string(update_count) + " packages can be upgraded");
    }
}

void check_ram_usage() {
    std::string date = get_current_datetime();
    log_message("[" + date + "] Checking RAM usage...");

    std::string free_output = exec("free -m");
    std::istringstream stream(free_output);
    std::string line;
    long ram_used = 0;
    while (std::getline(stream, line)) {
        if (line.find("Mem:") == 0) {
            std::istringstream line_stream(line);
            std::vector<std::string> parts;
            std::string part;
            while (line_stream >> part) {
                parts.push_back(part);
            }
            if (parts.size() >= 4) {
                ram_used = std::stol(parts[2]);
            }
            break;
        }
    }

    int ram_percent = (ram_used * 100) / RAM_TOTAL_MB;
    log_message("[" + date + "] RAM: " + std::to_string(ram_used) + "MB / " + std::to_string(RAM_TOTAL_MB) + "MB (" + std::to_string(ram_percent) + "%)");

    if (ram_percent > 90) {
        log_message("[" + date + "] 🔴 WARNING: RAM usage > 90%!");
    } else if (ram_percent > 80) {
        log_message("[" + date + "] 🟡 WARNING: RAM usage > 80%");
    }
}

void check_disk_space() {
    std::string date = get_current_datetime();
    log_message("[" + date + "] Checking disk space...");

    std::string df_output = exec("df -h /");
    std::istringstream stream(df_output);
    std::string line;
    std::getline(stream, line); // Überschrift
    if (std::getline(stream, line)) {
        std::istringstream line_stream(line);
        std::vector<std::string> parts;
        std::string part;
        while (line_stream >> part) {
            parts.push_back(part);
        }
        if (parts.size() >= 5) {
            std::string used = parts[2];
            std::string total = parts[1];
            std::string percent_str = parts[4];
            percent_str.erase(std::remove(percent_str.begin(), percent_str.end(), '%'), percent_str.end());
            int disk_percent = std::stoi(percent_str);
            log_message("[" + date + "] Disk: " + used + " / " + total + " (" + parts[4] + " used)");

            if (disk_percent > 90) {
                log_message("[" + date + "] 🔴 WARNING: Disk > 90%!");
            } else if (disk_percent > 80) {
                log_message("[" + date + "] 🟡 WARNING: Disk > 80%");
            }
        }
    }
}

void check_ntp_sync() {
    std::string date = get_current_datetime();
    log_message("[" + date + "] Checking NTP sync...");

    std::string timedatectl_output = exec("timedatectl status");
    if (timedatectl_output.find("NTP synchronized: yes") != std::string::npos) {
        log_message("[" + date + "] ✅ NTP synchronized");
    } else {
        log_message("[" + date + "] ⚠️ NTP not synchronized");
    }
}

void check_openclaw_gateway() {
    std::string date = get_current_datetime();
    log_message("[" + date + "] Checking OpenClaw Gateway...");

    std::string systemctl_output = exec("systemctl is-active openclaw-gateway");
    if (systemctl_output.find("active") != std::string::npos) {
        log_message("[" + date + "] ✅ OpenClaw Gateway running");
    } else {
        log_message("[" + date + "] 🔴 OpenClaw Gateway NOT running!");
        exec("systemctl restart openclaw-gateway");
    }
}

void check_load_average() {
    std::string date = get_current_datetime();
    std::string uptime_output = exec("uptime");
    std::size_t pos = uptime_output.find("load average:");
    if (pos != std::string::npos) {
        std::string load_str = uptime_output.substr(pos + 13);
        std::istringstream stream(load_str);
        std::string load1;
        stream >> load1;
        load1.erase(std::remove(load1.begin(), load1.end(), ','), load1.end());
        log_message("[" + date + "] Load Average: " + load1);
    }
}

int main() {
    std::string date = get_current_datetime();
    std::string hostname = get_hostname();
    std::string header = "[" + date + "] === Server Maintenance Check ===";
    log_message(header);

    check_updates();
    check_ram_usage();
    check_disk_space();
    check_ntp_sync();
    check_openclaw_gateway();
    check_load_average();

    std::string footer = "[" + date + "] === Maintenance Complete ===";
    log_message(footer);
    log_message("");

    return 0;
}
