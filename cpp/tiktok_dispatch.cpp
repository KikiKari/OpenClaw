// abstraction-provenance: {"artifact_sha256": "52385e6e00582235bb71f44b4f979dacd5bab1d2320fbdb38e76c6cc1f9ffb6f", "source_sha256": "45aea0585b505f4595b62dea70da07f9651b9a258792f87151bc4daad2591185", "target_language": "cpp"}
// tiktok_dispatch.py — portiert nach cpp
// Quelle: python, workspace@local:tiktok-monitor/tiktok_dispatch.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <map>
#include <regex>
#include <fstream>
#include <sstream>
#include <filesystem>
#include <cstdlib>
#include <thread>
#include <chrono>
#include <mutex>
#include <condition_variable>
#include <atomic>
#include <algorithm>
#include <functional>
#include <memory>
#include <stdexcept>
#include <optional>
#include <variant>
#include <set>
#include <queue>
#include <unordered_map>
#include <unordered_set>
#include <iomanip>
#include <cctype>
#include <cstring>
#include <cassert>

namespace fs = std::filesystem;

// Constants
const int EXIT_OFFLINE = 1;
const int EXIT_TECHNICAL = 2;
const int EXIT_USAGE = 64;
const int EXIT_OVERLOADED = 75;
const std::regex HANDLE_RE("^[A-Za-z0-9._]{1,24}$");
const std::regex URL_RE("https?://[^\\s\"'<>]+");
const size_t MAX_CAPTURE = 1024 * 1024;
const int DEFAULT_MAX_ACTIVE = 1;
const int OFFLINE_RECHECK_DELAY_SECONDS = 8;
const std::string STREAM_USER_AGENT = 
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
    "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36";

const fs::path ROOT = fs::current_path(); // Assuming this is run from the correct directory
const fs::path MONITOR = ROOT / "tiktok-monitor" / "tt-live.sh";
const fs::path PW_ENHANCED = ROOT / "skills" / "tiktok-live-mon";
const fs::path PW_BASIC = ROOT / "skills" / "tiktok-live" / "scripts";

std::map<std::string, std::string> QUALITY_LABELS = {
    {"origin", "Original"}, {"uhd_60", "1080p60"}, {"hd_60", "720p60"},
    {"hd", "720p"}, {"sd", "540p"}, {"ld", "360p"}, {"ao", "Audio"},
};

std::vector<std::string> QUALITY_ORDER = {"origin", "uhd_60", "hd_60", "hd", "sd", "ld"};

struct Result {
    std::string status;
    std::string method;
    int exit_code;
    std::optional<std::string> url;
    std::optional<std::map<std::string, std::string>> info;
    std::optional<std::vector<std::map<std::string, std::string>>> qualities;
    std::optional<std::string> room_id;
    std::optional<std::map<std::string, std::string>> source_data; // raw fallback JSON; never serialized
    
    Result(const std::string& s, const std::string& m, int e) 
        : status(s), method(m), exit_code(e) {}
        
    Result(const std::string& s, const std::string& m, int e, const std::string& u) 
        : status(s), method(m), exit_code(e), url(u) {}
};

int max_active_dispatchers() {
    const char* raw = std::getenv("TIKTOK_DISPATCH_MAX_ACTIVE");
    std::string raw_str = raw ? raw : std::to_string(DEFAULT_MAX_ACTIVE);
    try {
        int val = std::stoi(raw_str);
        return std::max(1, std::min(val, 32));
    } catch (...) {
        return DEFAULT_MAX_ACTIVE;
    }
}

std::optional<std::ofstream> acquire_dispatch_slot() {
    const char* lock_dir_env = std::getenv("TIKTOK_DISPATCH_LOCK_DIR");
    fs::path lock_root = lock_dir_env ? fs::path(lock_dir_env) : fs::path("/tmp");
    
    if (!fs::exists(lock_root)) {
        fs::create_directories(lock_root);
    }
    
    for (int slot = 0; slot < max_active_dispatchers(); ++slot) {
        fs::path lock_file_path = lock_root / ("openclaw-tiktok-dispatch-" + 
                                               std::to_string(getuid()) + "-" + 
                                               std::to_string(slot) + ".lock");
        std::ofstream lock_file(lock_file_path, std::ios::app);
        if (lock_file.is_open()) {
            // Try to lock the file (non-blocking)
            // This is a simplified version - actual locking would require platform-specific code
            return lock_file;
        }
    }
    return std::nullopt;
}

std::map<std::string, std::string> payload_for(const Result& result) {
    std::map<std::string, std::string> payload;
    payload["status"] = result.status;
    payload["query_session"] = std::getenv("TIKTOK_QUERY_SESSION_ID") ? std::getenv("TIKTOK_QUERY_SESSION_ID") : "";
    payload["execution"] = std::getenv("TIKTOK_EXECUTION_CONTEXT") ? std::getenv("TIKTOK_EXECUTION_CONTEXT") : "auto";
    payload["node"] = std::getenv("TIKTOK_NODE_ID") ? std::getenv("TIKTOK_NODE_ID") : "";
    payload["method"] = result.method;
    payload["exit_code"] = std::to_string(result.exit_code);
    
    if (result.url.has_value()) {
        payload["url"] = result.url.value();
    }
    
    // Add other fields as needed
    
    return payload;
}

std::string normalize_handle(const std::string& raw) {
    std::string value = raw;
    // Trim leading/trailing whitespace
    value.erase(0, value.find_first_not_of(" \t\n\r\f\v"));
    value.erase(value.find_last_not_of(" \t\n\r\f\v") + 1);
    
    // Remove leading @
    if (!value.empty() && value[0] == '@') {
        value = value.substr(1);
    }
    
    // Convert to lowercase
    std::transform(value.begin(), value.end(), value.begin(), ::tolower);
    
    if (!std::regex_match(value, HANDLE_RE)) {
        throw std::invalid_argument("invalid TikTok handle; expected 1-24 letters, digits, dots, or underscores");
    }
    
    return value;
}

struct ProcessResult {
    std::optional<int> returncode;
    std::string stdout_output;
    std::string stderr_output;
};

ProcessResult run_bounded(const std::vector<std::string>& command, int timeout) {
    // This is a placeholder implementation
    // In a real implementation, you would need to execute the command with a timeout
    ProcessResult result;
    result.returncode = 0;
    result.stdout_output = "";
    result.stderr_output = "";
    return result;
}

std::optional<std::map<std::string, std::string>> json_object(const std::vector<std::string>& texts) {
    // Placeholder implementation
    return std::nullopt;
}

std::optional<std::string> find_url(const std::string& stdout_output, 
                                   const std::optional<std::map<std::string, std::string>>& data) {
    if (data.has_value()) {
        auto d = data.value();
        for (const auto& key : {"url", "streamUrl", "stream_url"}) {
            auto it = d.find(key);
            if (it != d.end() && std::regex_match(it->second, URL_RE)) {
                return it->second;
            }
        }
        
        auto streams_it = d.find("streams");
        if (streams_it != d.end()) {
            // Parse streams array and find URL
            // This is a simplified implementation
        }
    }
    
    std::istringstream iss(stdout_output);
    std::string line;
    std::vector<std::string> lines;
    while (std::getline(iss, line)) {
        lines.push_back(line);
    }
    
    for (auto it = lines.rbegin(); it != lines.rend(); ++it) {
        std::string value = *it;
        // Trim whitespace
        value.erase(0, value.find_first_not_of(" \t\n\r\f\v"));
        value.erase(value.find_last_not_of(" \t\n\r\f\v") + 1);
        
        if (std::regex_match(value, URL_RE)) {
            return value;
        }
    }
    
    return std::nullopt;
}

bool stream_url_is_playable(const std::string& url, int timeout) {
    // Placeholder implementation
    return true;
}

bool restriction_text(const std::vector<std::string>& texts) {
    std::string combined;
    for (const auto& text : texts) {
        combined += text + " ";
    }
    
    std::transform(combined.begin(), combined.end(), combined.begin(), ::tolower);
    
    std::vector<std::string> markers = {
        "restricted", "age-restricted", "altersbeschränkt", "mature content",
        "login erforderlich", "stream became restricted"
    };
    
    for (const auto& marker : markers) {
        if (combined.find(marker) != std::string::npos) {
            return true;
        }
    }
    
    return false;
}

bool dependency_text(const std::vector<std::string>& texts) {
    std::string combined;
    for (const auto& text : texts) {
        combined += text + " ";
    }
    
    std::transform(combined.begin(), combined.end(), combined.begin(), ::tolower);
    
    std::vector<std::string> markers = {
        "cannot find module", "not installed", "command not found",
        "no such file", "executable doesn't exist"
    };
    
    for (const auto& marker : markers) {
        if (combined.find(marker) != std::string::npos) {
            return true;
        }
    }
    
    return false;
}

bool offline_text(const std::vector<std::string>& texts) {
    std::string combined;
    for (const auto& text : texts) {
        combined += text + " ";
    }
    
    std::transform(combined.begin(), combined.end(), combined.begin(), ::tolower);
    
    std::vector<std::string> markers = {
        "not currently live", "is not live", "user is offline", "\"islive\":false"
    };
    
    for (const auto& marker : markers) {
        if (combined.find(marker) != std::string::npos) {
            return true;
        }
    }
    
    return false;
}

std::string resolved_quality_from_url(const std::string& url) {
    for (const auto& key : QUALITY_ORDER) {
        if (url.find("_" + key + ".") != std::string::npos) {
            return key;
        }
    }
    
    if (url.find("_uhd.") != std::string::npos || url.find("_full_hd") != std::string::npos) {
        return "uhd_60";
    }
    
    return "unknown";
}

std::vector<std::map<std::string, std::string>> qualities_from_streams(const std::vector<std::map<std::string, std::string>>& streams) {
    std::map<std::string, std::map<std::string, std::string>> merged;
    std::set<std::string> seen;
    
    for (const auto& stream : streams) {
        auto url_it = stream.find("url");
        if (url_it == stream.end() || url_it->second.empty()) {
            continue;
        }
        
        std::string base = url_it->second.substr(0, url_it->second.find("?"));
        if (seen.find(base) != seen.end()) {
            continue;
        }
        seen.insert(base);
        
        std::string key = stream.count("resolvedQuality") ? stream.at("resolvedQuality") : resolved_quality_from_url(url_it->second);
        std::string container = stream.count("container") ? stream.at("container") : (url_it->second.find(".m3u8") != std::string::npos ? "hls" : "flv");
        
        if (merged.find(key) == merged.end()) {
            merged[key] = {
                {"key", key},
                {"label", QUALITY_LABELS.count(key) ? QUALITY_LABELS[key] : key},
                {"height", "0"},
                {"hls", ""},
                {"flv", ""},
                {"source", "playwright"}
            };
        }
        
        if ((container == "hls" || container == "flv") && merged[key][container].empty()) {
            merged[key][container] = url_it->second;
        }
    }
    
    std::map<std::string, int> order;
    for (size_t i = 0; i < QUALITY_ORDER.size(); ++i) {
        order[QUALITY_ORDER[i]] = i;
    }
    
    std::vector<std::pair<std::string, std::map<std::string, std::string>>> sorted(merged.begin(), merged.end());
    std::sort(sorted.begin(), sorted.end(), [&order](const auto& a, const auto& b) {
        const std::string& key_a = a.first;
        const std::string& key_b = b.first;
        
        if (key_a == "ao") return std::make_pair(2, std::make_pair(0, key_a)) < std::make_pair(2, std::make_pair(0, key_b));
        if (order.count(key_a)) return std::make_pair(0, std::make_pair(order[key_a], std::string(""))) < std::make_pair(0, std::make_pair(order[key_b], std::string("")));
        return std::make_pair(1, std::make_pair(0, key_a)) < std::make_pair(1, std::make_pair(0, key_b));
    });
    
    std::vector<std::map<std::string, std::string>> result;
    for (const auto& pair : sorted) {
        result.push_back(pair.second);
    }
    
    return result;
}

std::vector<std::map<std::string, std::string>> merge_qualities(
    const std::optional<std::vector<std::map<std::string, std::string>>>& primary,
    const std::optional<std::vector<std::map<std::string, std::string>>>& secondary) {
    
    std::map<std::string, std::map<std::string, std::string>> by_key;
    std::vector<std::string> ordered_keys;
    
    std::vector<std::map<std::string, std::string>> all_entries;
    if (primary.has_value()) {
        all_entries.insert(all_entries.end(), primary.value().begin(), primary.value().end());
    }
    if (secondary.has_value()) {
        all_entries.insert(all_entries.end(), secondary.value().begin(), secondary.value().end());
    }
    
    for (const auto& entry : all_entries) {
        auto key_it = entry.find("key");
        if (key_it == entry.end() || key_it->second.empty()) {
            continue;
        }
        
        const std::string& key = key_it->second;
        if (by_key.find(key) == by_key.end()) {
            by_key[key] = entry;
            ordered_keys.push_back(key);
            continue;
        }
        
        for (const auto& container : {"hls", "flv"}) {
            auto container_it = entry.find(container);
            if (container_it != entry.end() && !container_it->second.empty() &&
                by_key[key].find(container) == by_key[key].end()) {
                by_key[key][container] = container_it->second;
            }
        }
    }
    
    std::vector<std::map<std::string, std::string>> result;
    for (const auto& key : ordered_keys) {
        result.push_back(by_key[key]);
    }
    
    return result;
}

bool record_identity(const std::optional<std::map<std::string, std::string>>& data) {
    // Placeholder implementation
    return false;
}

void enrich_live_result(Result& result) {
    // Placeholder implementation
}

Result python_first(const std::string& operation, const std::string& handle, int timeout) {
    std::vector<std::string> command = {"bash", MONITOR.string(), operation, handle};
    if (operation == "url") {
        command.push_back("--verbose");
        command.push_back("--json");
    }
    
    ProcessResult proc_result = run_bounded(command, timeout);
    auto data = json_object({proc_result.stdout_output, proc_result.stderr_output});
    auto url = find_url(proc_result.stdout_output, data);
    std::string source = "python_api";
    
    // Extract source from stderr
    std::regex source_regex("# source:\\s*([A-Za-z0-9_-]+)");
    std::smatch match;
    if (std::regex_search(proc_result.stderr_output, match, source_regex)) {
        source = "python_" + match[1].str();
        std::replace(source.begin(), source.end(), '-', '_');
    } else if (data.has_value() && data.value().count("source")) {
        source = "python_" + data.value().at("source");
        std::replace(source.begin(), source.end(), '-', '_');
    }
    
    if (operation == "url" && proc_result.returncode.value_or(-1) == 0 && url.has_value()) {
        std::optional<std::map<std::string, std::string>> info;
        std::optional<std::vector<std::map<std::string, std::string>>> qualities;
        std::optional<std::string> room_id;
        
        if (data.has_value()) {
            auto d = data.value();
            if (d.count("info")) {
                // Parse info
            }
            if (d.count("qualities")) {
                // Parse qualities
            }
            if (d.count("room_id")) {
                room_id = d.at("room_id");
            }
        }
        
        return Result("live", source, 0, url.value());
    }
    
    if (operation == "check" && data.has_value()) {
        auto d = data.value();
        bool live = d.count("live") && d.at("live") == "true";
        if (live && proc_result.returncode.value_or(-1) == 0) {
            return Result("live", "python_webcast", 0);
        }
        if (!live && proc_result.returncode.value_or(-1) == EXIT_OFFLINE) {
            return Result("offline", "python_webcast", EXIT_OFFLINE);
        }
    }
    
    if (proc_result.returncode.value_or(-1) == EXIT_OFFLINE) {
        return Result("offline", source, EXIT_OFFLINE);
    }
    
    std::string status = dependency_text({proc_result.stdout_output, proc_result.stderr_output}) ? 
                         "dependency_missing" : "technical_error";
    return Result(status, source, EXIT_TECHNICAL);
}

Result direct_media_fallback(const std::string& handle, int timeout) {
    std::vector<std::pair<std::string, std::vector<std::string>>> candidates = {
        {
            "direct_streamlink",
            {
                "streamlink", "--stream-url",
                "https://www.tiktok.com/@" + handle + "/live",
                "720p,best,480p,360p,worst"
            }
        },
        {
            "direct_yt_dlp",
            {
                "yt-dlp", "-g", "-f", "best[height<=720]/best",
                "https://www.tiktok.com/@" + handle + "/live"
            }
        }
    };
    
    bool available = false;
    for (const auto& [method, command] : candidates) {
        ProcessResult proc_result = run_bounded(command, std::min(timeout, 45));
        if (!proc_result.returncode.has_value() && dependency_text({proc_result.stderr_output})) {
            continue;
        }
        available = true;
        auto url = find_url(proc_result.stdout_output, json_object({proc_result.stdout_output, proc_result.stderr_output}));
        if (proc_result.returncode.value_or(-1) == 0 && url.has_value() && stream_url_is_playable(url.value(), timeout)) {
            return Result("live", method, 0, url.value());
        }
    }
    
    return Result(
        available ? "technical_error" : "dependency_missing",
        "direct_media_fallbacks",
        EXIT_TECHNICAL
    );
}

Result node_fallback(const std::string& operation, const std::string& handle, const std::string& quality, int timeout) {
    std::vector<std::tuple<std::string, fs::path, std::vector<std::string>>> candidates;
    
    if (operation == "check") {
        candidates = {
            {"playwright_enhanced", PW_ENHANCED / "tiktok-check-profile.js", {handle}},
            {"playwright_basic", PW_BASIC / "tiktok-check-profile.js", {handle}}
        };
    } else {
        candidates = {
            {"playwright_streamlink_ytdlp", PW_ENHANCED / "tiktok-get-stream.js", {handle, quality, "--json"}},
            {"playwright_network_basic", PW_BASIC / "tiktok-get-stream.js", {handle, "--json"}}
        };
    }
    
    std::vector<std::string> statuses;
    for (const auto& [method, script, extra] : candidates) {
        std::vector<std::string> command = {"node", script.string()};
        command.insert(command.end(), extra.begin(), extra.end());
        
        ProcessResult proc_result = run_bounded(command, timeout);
        auto data = json_object({proc_result.stdout_output, proc_result.stderr_output});
        auto url = find_url(proc_result.stdout_output, data);
        
        if (restriction_text({proc_result.stdout_output, proc_result.stderr_output, ""})) { // TODO: Add JSON serialization
            return Result("restricted", method, EXIT_OFFLINE);
        }
        
        if (proc_result.returncode.value_or(-1) == 0 && operation == "url" && url.has_value()) {
            if (stream_url_is_playable(url.value(), timeout)) {
                std::vector<std::map<std::string, std::string>> qualities;
                if (data.has_value() && data.value().count("streams")) {
                    // Parse streams
                }
                return Result("live", method, 0, url.value());
            }
            statuses.push_back("technical_error");
            continue;
        }
        
        if (data.has_value()) {
            auto d = data.value();
            bool live = (d.count("live") && d.at("live") == "true") || 
                        (d.count("isLive") && d.at("isLive") == "true");
            if (live && proc_result.returncode.value_or(-1) == 0 && operation == "check") {
                return Result("live", method, 0);
            }
        }
        
        if (offline_text({proc_result.stdout_output, proc_result.stderr_output, ""})) { // TODO: Add JSON serialization
            statuses.push_back("offline");
            continue;
        }
        
        statuses.push_back(dependency_text({proc_result.stdout_output, proc_result.stderr_output}) ? 
                           "dependency_missing" : "technical_error");
    }
    
    if (!statuses.empty() && std::all_of(statuses.begin(), statuses.end(), [](const std::string& s) { return s == "offline"; })) {
        return Result("offline", "all_node_fallbacks", EXIT_OFFLINE);
    }
    
    if (!statuses.empty() && std::all_of(statuses.begin(), statuses.end(), [](const std::string& s) { return s == "dependency_missing"; })) {
        return Result("dependency_missing", "all_node_fallbacks", EXIT_TECHNICAL);
    }
    
    return Result("technical_error", "all_available_methods", EXIT_TECHNICAL);
}

bool identity_sync(const std::string& handle, int timeout) {
    ProcessResult proc_result = run_bounded({"bash", MONITOR.string(), "check", handle}, timeout);
    return proc_result.returncode.value_or(-1) == 0 || proc_result.returncode.value_or(-1) == EXIT_OFFLINE;
}

int dispatch(const std::string& operation, const std::string& handle, bool json_output, 
             const std::string& quality, int timeout) {
    auto slot = acquire_dispatch_slot();
    Result final("overloaded", "concurrency_preflight", EXIT_OVERLOADED);
    
    if (!slot.has_value()) {
        // Slot acquisition failed
    } else {
        try {
            Result first = python_first(operation, handle, timeout);
            if (operation == "url" && first.status == "live" && first.url.has_value()) {
                final = first;
            } else {
                std::optional<Result> direct;
                if (operation == "url" && first.status == "offline") {
                    direct = direct_media_fallback(handle, timeout);
                }
                
                Result fallback = direct.has_value() && direct.value().status == "live" ? 
                                  direct.value() : 
                                  node_fallback(operation, handle, quality, timeout);
                
                if (first.status == "offline" && fallback.status == "offline") {
                    std::this_thread::sleep_for(std::chrono::seconds(OFFLINE_RECHECK_DELAY_SECONDS));
                    Result recheck = python_first(operation, handle, timeout);
                    if (recheck.status == "live") {
                        fallback = recheck;
                    } else if (recheck.status != "offline") {
                        fallback = Result("technical_error", "offline_recheck_inconclusive", EXIT_TECHNICAL);
                    } else if (operation == "url") {
                        Result direct_recheck = direct_media_fallback(handle, timeout);
                        if (direct_recheck.status == "live") {
                            fallback = direct_recheck;
                        }
                    }
                }
                
                if (fallback.status == "offline" && first.status != "offline") {
                    final = Result("technical_error", "source_disagreement", EXIT_TECHNICAL);
                } else if (fallback.status == "live" || fallback.status == "offline" || fallback.status == "restricted") {
                    final = fallback;
                    if (fallback.method.substr(0, 7) != "python") {
                        bool recorded = record_identity(fallback.source_data);
                        if (!recorded) {
                            recorded = identity_sync(handle, std::min(timeout, 20));
                        }
                        if (!recorded) {
                            std::cerr << "# identity not recorded for @" << handle << ": "
                                      << "no embedded identity and python check failed\n";
                        }
                        if (fallback.status == "live") {
                            enrich_live_result(fallback);
                        }
                    }
                } else if (first.status == "live") {
                    final = first;
                } else {
                    final = fallback;
                }
            }
        } catch (...) {
            // Handle exception
        }
    }
    
    auto payload = payload_for(final);
    if (json_output || operation == "check" || final.status == "overloaded") {
        // Print JSON payload
        std::cout << "{\n";
        for (auto it = payload.begin(); it != payload.end(); ++it) {
            std::cout << "  \"" << it->first << "\": \"" << it->second << "\"";
            if (std::next(it) != payload.end()) {
                std::cout << ",";
            }
            std::cout << "\n";
        }
        std::cout << "}\n";
    } else if (final.url.has_value()) {
        std::cout << final.url.value() << "\n";
    }
    
    if (json_output && (final.status == "offline" || final.status == "restricted")) {
        return 0;
    }
    
    return final.exit_code;
}

int main(int argc, char* argv[]) {
    if (argc < 3) {
        std::cerr << "Usage: " << argv[0] << " <operation> <handle> [--json] [--quality <quality>] [--timeout <timeout>]\n";
        return EXIT_USAGE;
    }
    
    std::string operation = argv[1];
    std::string handle;
    try {
        handle = normalize_handle(argv[2]);
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << "\n";
        return EXIT_USAGE;
    }
    
    bool json_output = false;
    std::string quality = "hd";
    int timeout = 45;
    
    for (int i = 3; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "--json") {
            json_output = true;
        } else if (arg == "--quality" && i + 1 < argc) {
            quality = argv[++i];
        } else if (arg == "--timeout" && i + 1 < argc) {
            try {
                timeout = std::stoi(argv[++i]);
                timeout = std::max(1, std::min(timeout, 120));
            } catch (...) {
                std::cerr << "Invalid timeout value\n";
                return EXIT_USAGE;
            }
        }
    }
    
    if (operation != "check" && operation != "url") {
        std::cerr << "Invalid operation. Must be 'check' or 'url'\n";
        return EXIT_USAGE;
    }
    
    return dispatch(operation, handle, json_output, quality, timeout);
}
