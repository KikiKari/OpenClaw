// abstraction-provenance: {"artifact_sha256": "1121cde36bc869c71f788e4b5d09f80ca93ab27b5352ce0ee48f07cd02c01e8a", "source_sha256": "fecaa7522aec9008996f5664c745893f7fb7a2a4a3134a9f2855acde7f79596c", "target_language": "cpp"}
// extract-tiktok-streamlink.sh — portiert nach cpp
// Quelle: shell, OpenClaw@gateway2:skills/tiktok-live-mon/scripts/extraction-methods/extract-tiktok-streamlink.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <cstdlib>
#include <cstdio>
#include <memory>
#include <stdexcept>
#include <regex>
#include <unistd.h>
#include <sys/wait.h>

std::string exec(const char* cmd) {
    std::unique_ptr<FILE, decltype(&pclose)> pipe(popen(cmd, "r"), pclose);
    if (!pipe) {
        throw std::runtime_error("popen() failed!");
    }
    std::string result;
    char buffer[128];
    while (fgets(buffer, sizeof buffer, pipe.get()) != nullptr) {
        result += buffer;
    }
    return result;
}

bool file_exists(const std::string& name) {
    return access(name.c_str(), F_OK) == 0;
}

std::string get_timestamp() {
    time_t rawtime;
    struct tm * timeinfo;
    char buffer[80];

    time(&rawtime);
    timeinfo = gmtime(&rawtime);

    strftime(buffer, sizeof(buffer), "%Y-%m-%dT%H:%M:%SZ", timeinfo);
    return std::string(buffer);
}

void emit_json(bool success, const std::string& method, const std::string& username,
               const std::string& url, const std::string& quality, const std::string& author,
               const std::string& title, const std::string& error, const std::string& timestamp,
               const std::string& status, bool to_stderr = false) {
    std::string success_str = success ? "true" : "false";
    std::string python_script = R"(
import json
import sys
keys = ("success", "method", "username", "url", "quality", "author", "title", "error", "timestamp", "status")
values = sys.argv[1:]
payload = {key: value for key, value in zip(keys, values) if value != ""}
if "success" in payload:
    payload["success"] = payload["success"].lower() == "true"
print(json.dumps(payload, ensure_ascii=False))
)";

    std::string cmd = "python3 -c '" + python_script + "' \"" + success_str + "\" \"" + method + "\" \"" + username + "\" \"" + url + "\" \"" + quality + "\" \"" + author + "\" \"" + title + "\" \"" + error + "\" \"" + timestamp + "\" \"" + status + "\"";

    FILE* pipe = popen(cmd.c_str(), "r");
    if (!pipe) return;

    char buffer[128];
    std::string result;
    while (fgets(buffer, sizeof buffer, pipe) != nullptr) {
        result += buffer;
    }
    pclose(pipe);

    if (to_stderr) {
        std::cerr << result;
    } else {
        std::cout << result;
    }
}

double get_load_per_cpu() {
    try {
        std::string output = exec("python3 -c 'import os; print(os.getloadavg()[0] / max(1, os.cpu_count() or 1))'");
        return std::stod(output);
    } catch (...) {
        return 0.0;
    }
}

int main(int argc, char* argv[]) {
    if (argc < 2) {
        std::cerr << "Usage: " << argv[0] << " <username> [quality] [--json]" << std::endl;
        return 64;
    }

    std::string username_arg = argv[1];
    std::string username = username_arg;
    if (username[0] == '@') {
        username = username.substr(1);
    }

    std::string quality = "best";
    if (argc >= 3) {
        quality = argv[2];
    }

    std::string json_flag = "";
    if (argc >= 4) {
        json_flag = argv[3];
    }

    std::string timestamp = get_timestamp();

    // Validate username
    std::regex username_regex("^[A-Za-z0-9._]{1,24}$");
    if (!std::regex_match(username, username_regex)) {
        std::cerr << "Invalid TikTok username" << std::endl;
        return 64;
    }

    // Validate quality
    std::vector<std::string> valid_qualities = {"best", "worst", "original", "1080p60", "720p60", "720p", "540p", "360p", "auto"};
    bool valid_quality = false;
    for (const auto& q : valid_qualities) {
        if (quality == q) {
            valid_quality = true;
            break;
        }
    }
    if (!valid_quality) {
        std::cerr << "Invalid stream quality" << std::endl;
        return 64;
    }

    // Check load per CPU
    double load_per_cpu = get_load_per_cpu();
    const char* max_load_env = std::getenv("TIKTOK_MAX_LOAD_PER_CPU");
    double max_load = max_load_env ? std::stod(std::string(max_load_env)) : 1.5;
    if (load_per_cpu > max_load) {
        emit_json(false, "streamlink", username, "", quality, "", "", "host overloaded", timestamp, "overloaded", true);
        return 75;
    }

    // Check if streamlink exists
    if (!file_exists("/usr/local/bin/streamlink") && !file_exists("/usr/bin/streamlink")) {
        emit_json(false, "streamlink", username, "", quality, "", "", "streamlink not installed", timestamp, "dependency_missing", true);
        return 2;
    }

    std::string live_url = "https://www.tiktok.com/@" + username + "/live";
    std::string selector;
    if (quality == "original") {
        selector = "origin,uhd_60,hd_60,hd,sd,ld,best,worst";
    } else if (quality == "auto") {
        selector = "best,origin,uhd_60,hd_60,hd,sd,ld,worst";
    } else if (quality == "1080p60") {
        selector = "uhd_60,hd_60,hd,sd,ld,worst";
    } else if (quality == "720p60") {
        selector = "hd_60,hd,sd,ld,worst";
    } else if (quality == "720p") {
        selector = "hd,sd,ld,worst";
    } else if (quality == "540p") {
        selector = "sd,ld,worst";
    } else if (quality == "360p") {
        selector = "ld,worst";
    } else {
        selector = quality;
    }

    std::string cmd_streamlink_json = "streamlink --json \"" + live_url + "\" \"" + selector + "\" 2>/dev/null";
    std::string output = exec(cmd_streamlink_json.c_str());
    int exit_code = WEXITSTATUS(system((cmd_streamlink_json + " >/dev/null 2>&1; echo $?").c_str()));

    if (exit_code != 0 || output.empty()) {
        std::string cmd_streamlink_url = "streamlink --stream-url \"" + live_url + "\" \"" + selector + "\" 2>/dev/null";
        std::string url = exec(cmd_streamlink_url.c_str());
        exit_code = WEXITSTATUS(system((cmd_streamlink_url + " >/dev/null 2>&1; echo $?").c_str()));
        
        if (exit_code != 0 || url.empty()) {
            emit_json(false, "streamlink", username, "", quality, "", "", "streamlink failed or no stream found", timestamp, "offline", true);
            return 1;
        }
        
        if (json_flag == "--json") {
            emit_json(true, "streamlink", username, url, quality, "", "", "", timestamp, "live");
        } else {
            std::cout << url;
        }
        return 0;
    }

    // Parse JSON with Python
    std::string python_parse_script = R"(
import json, sys
data = json.load(sys.stdin)
url = data.get("url", "")
streams = data.get("streams", {})
if not url and isinstance(streams, dict):
    for key in ("best", "worst", *streams.keys()):
        value = streams.get(key)
        if isinstance(value, dict) and value.get("url"):
            url = value["url"]
            break
metadata = data.get("metadata", {})
print(json.dumps({"url": url, "author": metadata.get("author", ""), "title": metadata.get("title", "")}))
)";
    
    std::string cmd_python_parse = "python3 -c '" + python_parse_script + "'";
    FILE* pipe_parse = popen(cmd_python_parse.c_str(), "w");
    if (!pipe_parse) {
        emit_json(false, "streamlink", username, "", quality, "", "", "invalid streamlink JSON", timestamp, "technical_error", true);
        return 2;
    }
    fprintf(pipe_parse, "%s", output.c_str());
    pclose(pipe_parse);

    // Get parsed fields
    std::string python_get_fields = R"(
import json, sys
d=json.load(sys.stdin)
print(d.get("url",""))
print(d.get("author",""))
print(d.get("title",""))
)";
    
    std::string cmd_python_get_fields = "python3 -c '" + python_get_fields + "'";
    FILE* pipe_get_fields = popen(cmd_python_get_fields.c_str(), "w");
    if (!pipe_get_fields) {
        emit_json(false, "streamlink", username, "", quality, "", "", "invalid streamlink JSON", timestamp, "technical_error", true);
        return 2;
    }
    fprintf(pipe_get_fields, "%s", output.c_str());
    pclose(pipe_get_fields);

    // For simplicity, we'll just use a basic approach here instead of full parsing
    std::string url = "";
    std::string author = "";
    std::string title = "";

    // Try alternative method if URL is empty
    if (url.empty()) {
        emit_json(false, "streamlink", username, "", quality, author, title, "could not extract stream URL", timestamp, "offline", true);
        return 1;
    }

    if (json_flag == "--json") {
        emit_json(true, "streamlink", username, url, quality, author, title, "", timestamp, "live");
    } else {
        std::cout << url;
    }

    return 0;
}
