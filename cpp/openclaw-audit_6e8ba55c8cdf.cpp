// abstraction-provenance: {"artifact_sha256": "54d9b2b85dc1c724703be19b863cce179a066ccdf295f1e5dfdd294b358484dd", "source_sha256": "e51b94641336291974fe14bf4bb7299a75ec7dcce49e1d413282c8043e9f09f1", "target_language": "cpp"}
// openclaw-audit.sh — portiert nach cpp
// Quelle: shell, OpenClaw@gateway1:scripts/openclaw-audit.sh
// auch in: OpenClaw@gateway2:scripts/openclaw-audit.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <sstream>
#include <vector>
#include <string>
#include <ctime>
#include <chrono>
#include <filesystem>
#include <cstdlib>
#include <cstdio>
#include <memory>
#include <stdexcept>

namespace fs = std::filesystem;

class OpenClawAudit {
private:
    std::string script_dir;
    std::string date_stamp;
    std::string out_file;
    std::vector<std::string> oc_base = {"openclaw", "--no-color"};
    
    std::string getCurrentTime() {
        auto now = std::chrono::system_clock::now();
        auto time_t = std::chrono::system_clock::to_time_t(now);
        std::stringstream ss;
        ss << std::put_time(std::localtime(&time_t), "%Y-%m-%d");
        return ss.str();
    }
    
    std::string getISOTime() {
        auto now = std::chrono::system_clock::now();
        auto time_t = std::chrono::system_clock::to_time_t(now);
        std::stringstream ss;
        ss << std::put_time(std::localtime(&time_t), "%Y-%m-%dT%H:%M:%S%z");
        return ss.str();
    }
    
    std::string execCommand(const std::vector<std::string>& cmd) {
        std::stringstream cmd_ss;
        for (size_t i = 0; i < cmd.size(); ++i) {
            if (i > 0) cmd_ss << " ";
            cmd_ss << cmd[i];
        }
        
        std::string command = cmd_ss.str() + " 2>&1";
        std::unique_ptr<FILE, decltype(&pclose)> pipe(popen(command.c_str(), "r"), pclose);
        
        if (!pipe) {
            throw std::runtime_error("popen() failed!");
        }
        
        std::stringstream result;
        char buffer[128];
        while (fgets(buffer, sizeof buffer, pipe.get()) != nullptr) {
            result << buffer;
        }
        
        int rc = pclose(pipe.release());
        result << "[exit: " << rc << "]";
        return result.str();
    }
    
    void writeHeader(std::ofstream& file) {
        file << "================================================================\n";
        file << "OpenClaw audit run\n";
        file << "Started:  " << getISOTime() << "\n";
        file << "Host:     " << std::getenv("HOSTNAME") ? std::getenv("HOSTNAME") : "unknown" << "\n";
        file << "User:     " << std::getenv("USER") ? std::getenv("USER") : "unknown" << "\n";
        
        // Get version
        std::string version = "unknown";
        try {
            version = execCommand({"openclaw", "--version"});
            size_t pos = version.find("\n[exit:");
            if (pos != std::string::npos) {
                version = version.substr(0, pos);
            }
        } catch (...) {
            version = "unknown";
        }
        file << "Version:  " << version << "\n";
        file << "Output:   " << out_file << "\n";
        file << "================================================================\n";
    }
    
    void runCmd(std::ofstream& file, const std::string& title, const std::vector<std::string>& cmd) {
        file << "\n";
        file << "----------------------------------------------------------------\n";
        file << "### " << title << "\n";
        file << "### $ ";
        for (size_t i = 0; i < cmd.size(); ++i) {
            if (i > 0) file << " ";
            file << cmd[i];
        }
        file << "\n";
        file << "### " << getISOTime() << "\n";
        file << "----------------------------------------------------------------\n";
        
        try {
            std::string output = execCommand(cmd);
            file << output << "\n";
        } catch (const std::exception& e) {
            file << "Error executing command: " << e.what() << "\n[exit: 1]\n";
        }
    }
    
public:
    OpenClawAudit() {
        // Get script directory (current working directory in this context)
        script_dir = fs::current_path().string();
        date_stamp = getCurrentTime();
        out_file = script_dir + "/openclaw-audit-" + date_stamp + ".log";
    }
    
    void run() {
        std::ofstream out(out_file);
        if (!out.is_open()) {
            throw std::runtime_error("Could not open output file: " + out_file);
        }
        
        writeHeader(out);
        
        runCmd(out, "tasks audit --severity error", {oc_base[0], oc_base[1], "tasks", "audit", "--severity", "error"});
        runCmd(out, "secrets audit", {oc_base[0], oc_base[1], "secrets", "audit"});
        runCmd(out, "security audit", {oc_base[0], oc_base[1], "security", "audit"});
        runCmd(out, "plugins doctor", {oc_base[0], oc_base[1], "plugins", "doctor"});
        runCmd(out, "plugins deps", {oc_base[0], oc_base[1], "plugins", "deps"});
        runCmd(out, "plugins registry", {oc_base[0], oc_base[1], "plugins", "registry"});
        runCmd(out, "skills check", {oc_base[0], oc_base[1], "skills", "check"});
        runCmd(out, "hooks check", {oc_base[0], oc_base[1], "hooks", "check"});
        runCmd(out, "gateway status --deep", {oc_base[0], oc_base[1], "gateway", "status", "--deep"});
        runCmd(out, "channels status --probe", {oc_base[0], oc_base[1], "channels", "status", "--probe"});
        runCmd(out, "memory status --deep", {oc_base[0], oc_base[1], "memory", "status", "--deep"});
        runCmd(out, "sessions --all-agents", {oc_base[0], oc_base[1], "sessions", "--all-agents"});
        runCmd(out, "tasks list", {oc_base[0], oc_base[1], "tasks", "list"});
        runCmd(out, "cron list", {oc_base[0], oc_base[1], "cron", "list"});
        
        out << "\n";
        out << "================================================================\n";
        out << "Audit complete: " << getISOTime() << "\n";
        out << "================================================================\n";
        
        out.close();
        std::cout << "Audit complete. Output: " << out_file << std::endl;
    }
};

int main() {
    try {
        OpenClawAudit audit;
        audit.run();
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }
    
    return 0;
}
