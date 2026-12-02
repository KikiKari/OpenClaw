// abstraction-provenance: {"artifact_sha256": "16023f8938ed0975269564a9f7acaa0386be536b790a93fba369150868a22182", "source_sha256": "2b7a1d81f244d6b3ab8d53851c796cd420a8e98ffc23a716c3228e416747aa57", "target_language": "cpp"}
// abstractions_observer.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/abstractions_observer.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <algorithm>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <deque>
#include <exception>
#include <filesystem>
#include <fstream>
#include <functional>
#include <iomanip>
#include <iostream>
#include <map>
#include <memory>
#include <mutex>
#include <optional>
#include <regex>
#include <set>
#include <sstream>
#include <string>
#include <thread>
#include <tuple>
#include <unordered_map>
#include <unordered_set>
#include <utility>
#include <vector>

#include <fcntl.h>
#include <sys/file.h>
#include <unistd.h>

#include "observation_queue.hpp"
#include "projects_pool_sync.hpp"
#include "linear_reporter.hpp"
#include "github_actions_inbox.hpp"
#include "batch_state.hpp"
#include "actions_batch_service.hpp"
#include "source_index.hpp"
#include "dependabot_monitor.hpp"

namespace fs = std::filesystem;

const std::string TEAM = "team_AHshglW3k9jPfdsJXOGjTwxP";
const std::unordered_map<std::string, std::string> PROJECTS = {
    {"abstractions", "prj_nvySXM9dof9UKritNCRtClgut7Gz"},
    {"openclaw", "prj_zLYsKA7IrQhCJLrTl2i9sfn2ueiM"}
};
const int MAX_ATTEMPTS = 288;
const size_t MAX_LOG_BYTES = 20 * 1024 * 1024;

const std::vector<std::tuple<std::string, std::string, std::string>> FINDING_RULES = {
    {"runner_start_deadline_exceeded", "runner_start_deadline_exceeded", "high"},
    {"runner_result_deadline_exceeded", "gateway result not received within runner deadline", "high"},
    {"node_invoke_timeout", "\\bnode invoke timed out\\b", "medium"},
    {"session_claim_owned", "(?=.*source\\.claim)(?=.*claim\\.owned)", "low"},
    {"actions_node20_deprecated", "\\bnode\\.js 20 is deprecated\\b", "medium"},
    {"dependency_vulnerability_critical", "\\bcritical\\s+severity\\s+vulnerabilit(?:y|ies)\\b", "critical"},
    {"provider_usage_limit", "\\b(?:usage limit exceeded|free issue limit|quota exceeded|api key budget limit exceeded)\\b", "high"},
    {"provider_rate_limit", "\\b(?:rate limit(?:ed|ing)?|too many requests|http 429)\\b", "medium"},
    {"provider_billing_limit", "\\b(?:insufficient (?:credits|funds|balance)|billing (?:limit|quota|hard limit)|payment required|out of (?:credits|balance)|credit balance (?:is )?(?:too low|exhausted))\\b", "high"},
    {"dependency_update_required", "\\b(?:node\\.js 20 is deprecated|npm (?:warn|warning) deprecated|unsupported engine|please upgrade (?:node|npm)|dependency update required)\\b", "medium"},
    {"dependency_vulnerability_moderate", "\\bmoderate\\s+severity\\s+vulnerabilit(?:y|ies)\\b", "medium"},
    {"dependency_vulnerability_high", "\\bhigh\\s+severity\\s+vulnerabilit(?:y|ies)\\b", "high"},
    {"github_authentication", "\\b(?:bad credentials|resource not accessible by integration)\\b", "high"},
    {"deployment_failure", "\\b(?:build failed|deployment failed|error: command .* exited)\\b", "high"},
    {"npm_install_scripts", "\\b(?:install-scripts|allowscripts)\\b", "medium"},
    {"npm_unknown_config", "\\bunknown env config\\b", "medium"},
    {"git_submodule_fetch", "\\bfailed to fetch (?:one or more )?git submodules\\b", "medium"},
    {"count_publication_concurrent_updates", "\\bcould not publish counts after (?:twelve|12) attempts\\b", "high"}
};

const int SYNC_INTERVAL = 3 * 60 * 60;
const int SYNC_RETRY = 5 * 60;
const int SYNC_LEASE = 35 * 60;

class Logger {
private:
    std::ofstream file_stream;
    std::mutex mutex_;
    
public:
    enum Level { DEBUG = 0, INFO = 1, WARNING = 2, ERROR = 3 };
    Level level;
    
    Logger(const std::string& path, Level lvl) : level(lvl) {
        file_stream.open(path, std::ios::app);
    }
    
    template<typename... Args>
    void log(Level msg_level, const std::string& format, Args... args) {
        if (msg_level >= level) {
            std::lock_guard<std::mutex> lock(mutex_);
            auto now = std::time(nullptr);
            char buffer[100];
            std::strftime(buffer, sizeof(buffer), "%Y-%m-%d %H:%M:%S", std::localtime(&now));
            std::ostringstream oss;
            oss << buffer << " ";
            switch(msg_level) {
                case DEBUG: oss << "DEBUG "; break;
                case INFO: oss << "INFO "; break;
                case WARNING: oss << "WARNING "; break;
                case ERROR: oss << "ERROR "; break;
            }
            
            // Simple printf-style formatting
            char formatted[1024];
            snprintf(formatted, sizeof(formatted), format.c_str(), args...);
            oss << formatted << "\n";
            file_stream << oss.str();
            file_stream.flush();
        }
    }
    
    template<typename... Args>
    void info(const std::string& format, Args... args) {
        log(INFO, format, args...);
    }
    
    template<typename... Args>
    void warning(const std::string& format, Args... args) {
        log(WARNING, format, args...);
    }
    
    template<typename... Args>
    void error(const std::string& format, Args... args) {
        log(ERROR, format, args...);
    }
};

Logger LOG("/tmp/abstractions-observer.log", Logger::INFO);

void configure_logging() {
    std::string level_name = std::getenv("ABSTRACTIONS_OBSERVER_LOG_LEVEL") ? 
                              std::getenv("ABSTRACTIONS_OBSERVER_LOG_LEVEL") : "INFO";
    std::transform(level_name.begin(), level_name.end(), level_name.begin(), ::toupper);
    
    if (level_name == "DEBUG") LOG.level = Logger::DEBUG;
    else if (level_name == "INFO") LOG.level = Logger::INFO;
    else if (level_name == "WARNING") LOG.level = Logger::WARNING;
    else if (level_name == "ERROR") LOG.level = Logger::ERROR;
    else throw std::runtime_error("invalid observer log level");
}

void record_run(const std::string& run_id, const std::string& status, const std::string& summary = "{}") {
    auto db = connect();
    db->execute("CREATE TABLE IF NOT EXISTS observer_runs (run_id TEXT PRIMARY KEY, started_at INTEGER NOT NULL, "
                "finished_at INTEGER, status TEXT NOT NULL, summary TEXT NOT NULL)");
    auto now = static_cast<int>(std::time(nullptr));
    if (status == "running") {
        db->execute("INSERT INTO observer_runs VALUES (?, ?, NULL, ?, ?)", {run_id, std::to_string(now), status, "{}"});
    } else {
        auto changed = db->execute("UPDATE observer_runs SET finished_at=?,status=?,summary=? WHERE run_id=? AND status='running'",
                                   {std::to_string(now), status, summary, run_id});
        if (changed != 1) {
            throw std::runtime_error("observer execution receipt missing");
        }
    }
}

int reconcile_abandoned_runs() {
    auto db = connect();
    db->execute("CREATE TABLE IF NOT EXISTS observer_runs (run_id TEXT PRIMARY KEY, started_at INTEGER NOT NULL, finished_at INTEGER, status TEXT NOT NULL, summary TEXT NOT NULL)");
    auto rows = db->execute("SELECT run_id,summary FROM observer_runs WHERE status='running' AND finished_at IS NULL").fetchall();
    int count = 0;
    for (const auto& row : rows) {
        std::string summary_str = row[1];
        std::map<std::string, std::string> summary;
        // In real implementation would parse JSON here
        summary["recovery"] = "previous_process_not_running";
        summary["observed_at"] = std::to_string(static_cast<int>(std::time(nullptr)));
        summary["end_time"] = "unknown";
        summary["signal_sender"] = "unknown";
        // Convert back to JSON string
        std::string json_summary = "{}"; // Placeholder for actual JSON conversion
        db->execute("UPDATE observer_runs SET status='interrupted',summary=? WHERE run_id=? AND status='running' AND finished_at IS NULL",
                    {json_summary, row[0]});
        count++;
    }
    return count;
}

std::string synchronize_if_due() {
    auto now = static_cast<int>(std::time(nullptr));
    auto db = connect();
    db->execute("CREATE TABLE IF NOT EXISTS observer_tasks ("
                "name TEXT PRIMARY KEY, next_run INTEGER NOT NULL, "
                "last_status TEXT NOT NULL, last_result TEXT NOT NULL)");
    db->execute("INSERT OR IGNORE INTO observer_tasks VALUES (?, 0, ?, ?)",
                {"projects_pool_sync", "pending", "{}"});
    auto claimed = db->execute("UPDATE observer_tasks SET next_run=?, last_status=? "
                                "WHERE name=? AND next_run<=?",
                                {std::to_string(now + SYNC_LEASE), "running", "projects_pool_sync", std::to_string(now)});
    if (!claimed) {
        return "not_due";
    }
    try {
        auto result = sync_once();
        std::string status = "succeeded";
        int next_run = static_cast<int>(std::time(nullptr)) + SYNC_INTERVAL;
        db->execute("UPDATE observer_tasks SET next_run=?, last_status=?, last_result=? WHERE name=?",
                    {std::to_string(next_run), status, "{}", "projects_pool_sync"});
        return status;
    } catch (...) {
        std::string result = "{}";
        std::string status = "failed";
        int next_run = static_cast<int>(std::time(nullptr)) + SYNC_RETRY;
        db->execute("UPDATE observer_tasks SET next_run=?, last_status=?, last_result=? WHERE name=?",
                    {std::to_string(next_run), status, result, "projects_pool_sync"});
        return status;
    }
}

// Placeholder for HTTP functionality
std::string http_get(const std::string& url, const std::string& token) {
    // This would need to be implemented with a proper HTTP library like libcurl
    return "{}";
}

std::map<std::string, std::string> log_summary(const std::string& text) {
    std::istringstream iss(text);
    std::string line;
    std::vector<std::string> lines;
    while (std::getline(iss, line)) {
        lines.push_back(line);
    }
    
    std::vector<std::map<std::string, std::string>> findings;
    for (const auto& rule : FINDING_RULES) {
        const std::string& code = std::get<0>(rule);
        const std::string& pattern_str = std::get<1>(rule);
        const std::string& priority = std::get<2>(rule);
        
        std::regex pattern(pattern_str, std::regex_constants::icase);
        int count = 0;
        for (const auto& line : lines) {
            if (std::regex_search(line, pattern)) {
                if (!(code == "dependency_update_required" && 
                      std::regex_search(line, std::regex("\\bnode\\.js 20 is deprecated\\b", std::regex_constants::icase)))) {
                    count++;
                }
            }
        }
        if (count > 0) {
            findings.push_back({{"rule", code}, {"priority", priority}, {"count", std::to_string(count)}});
        }
    }
    
    int error_count = 0;
    int warning_count = 0;
    std::regex error_pattern("\\b(error|failed|fatal)\\b", std::regex_constants::icase);
    std::regex warning_pattern("\\b(warning|warn)\\b", std::regex_constants::icase);
    
    for (const auto& line : lines) {
        if (std::regex_search(line, error_pattern)) error_count++;
        if (std::regex_search(line, warning_pattern)) warning_count++;
    }
    
    return {
        {"lines", std::to_string(lines.size())},
        {"errors", std::to_string(error_count)},
        {"warnings", std::to_string(warning_count)},
        {"findings", ""} // Would need proper JSON serialization
    };
}

std::map<std::string, std::string> github_log(const std::string& repo, int run_id, const std::string& token, 
                                               std::vector<std::tuple<std::string, std::string, std::string>>* raw_logs = nullptr) {
    // Implementation would require HTTP client and ZIP handling
    return {{"status", "unavailable"}};
}

std::map<std::string, std::string> vercel_log(const std::string& deployment_id, const std::string& token, 
                                              std::vector<std::tuple<std::string, std::string, std::string>>* raw_logs = nullptr,
                                              const std::string& repo = "", const std::string& sha = "", 
                                              const std::string& project = "", const std::string& state = "") {
    // Implementation would require HTTP client
    return {{"status", "unavailable"}};
}

std::map<std::string, std::string> examine(const std::string& repo, const std::string& sha, 
                                           const std::string& github_token, const std::string& vercel_token,
                                           std::vector<std::tuple<std::string, std::string, std::string>>* raw_logs = nullptr) {
    if (github_token.empty() || vercel_token.empty()) {
        return {{"status", "credentials_missing"}};
    }
    
    // Placeholder implementation
    return {{"status", "observed"}};
}

std::map<std::string, std::string> run_once() {
    std::string github_token = std::getenv("GITHUB_TOKEN") ? std::getenv("GITHUB_TOKEN") : 
                              (std::getenv("GH_TOKEN") ? std::getenv("GH_TOKEN") : 
                               (std::getenv("GH_ACCESS_TOKEN") ? std::getenv("GH_ACCESS_TOKEN") : ""));
                               
    std::string vercel_token = std::getenv("VERCEL_KEY") ? std::getenv("VERCEL_KEY") : 
                               (std::getenv("VERCEL_CODEX") ? std::getenv("VERCEL_CODEX") : "");
                               
    std::vector<std::map<std::string, std::string>> requests;
    std::vector<std::string> errors;
    
    // Placeholder for various monitoring functions
    
    std::vector<std::tuple<std::string, std::string, std::string>> sync_status = synchronize_if_due();
    if (sync_status == "failed") {
        errors.push_back("projects_sync");
        LOG.warning("Projects-Abgleich nicht abgeschlossen");
    }
    
    auto now = static_cast<int>(std::time(nullptr));
    auto db = connect();
    auto rows = db->execute("SELECT repository,commit_sha,branch,attempts FROM publications "
                             "WHERE status != 'complete' AND next_check <= ? ORDER BY created_at LIMIT 20", 
                             {std::to_string(now)}).fetchall();
                             
    for (const auto& row : rows) {
        std::string repo = row[0];
        std::string sha = row[1];
        std::string branch = row[2];
        int attempts = std::stoi(row[3]);
        
        std::vector<std::tuple<std::string, std::string, std::string>> raw_logs;
        std::string priority;
        int provider_retry_after = 0;
        std::map<std::string, std::string> result;
        std::string status;
        
        try {
            result = examine(repo, sha, github_token, vercel_token, 
                           priority == "2" ? &raw_logs : nullptr);
            if (result["status"] == "credentials_missing") {
                errors.push_back("publication_credentials_missing");
                // dependabot.health("publication_api", repo, "credentials_missing");
            }
            
            // Simplified logic for demonstration
            bool actions_done = true;
            bool deployment_done = true;
            bool failed = false;
            
            if (result.find("kind") != result.end() && result.at("kind") == "rate_limited" && 
                (result.find("state") != result.end() && (result.at("state") == "failure" || result.at("state") == "error"))) {
                status = "deployment_rate_limited";
            } else if (failed) {
                status = "failure_observed";
            } else if (actions_done && deployment_done) {
                status = "terminal_observed";
            } else {
                status = result.count("status") ? result.at("status") : "pending";
            }
        } catch (...) {
            result = {{"status", "api_error"}};
            status = "api_error";
            errors.push_back("publication_api");
            // dependabot.health("publication_api", repo, "transport_error");
            LOG.warning("Veröffentlichungsprüfung nicht verfügbar");
        }
        
        if (result.count("status") && result.at("status") == "observed") {
            try {
                // result["linear_report"] = report_to_linear(repo, sha, result, raw_logs, priority);
                // dependabot.health("linear", repo, "ok");
            } catch (...) {
                result["linear_report"] = "retry_pending";
                errors.push_back("linear_report");
                // dependabot.health("linear", repo, state, code);
                LOG.warning("Linear-Meldung offen");
            }
        }
        
        attempts += 1;
        if (attempts >= MAX_ATTEMPTS && status != "complete") {
            status = "unresolved";
        }
        
        int retry_at = static_cast<int>(std::time(nullptr)) + (status == "unresolved" ? 86400 : std::max(300, provider_retry_after));
        
        auto db = connect();
        db->execute("UPDATE publications SET attempts=?,updated_at=?,next_check=?,status=?,summary=? "
                    "WHERE repository=? AND commit_sha=?", 
                    {std::to_string(attempts), std::to_string(static_cast<int>(std::time(nullptr))), 
                     std::to_string(retry_at), status, "{}", repo, sha});
    }
    
    LOG.info("Observer: %d Eintraege bearbeitet", static_cast<int>(rows.size()));
    
    return {{"requests", std::to_string(requests.size())}, 
            {"publications", std::to_string(rows.size())}, 
            {"errors", ""}}; // Would need proper JSON serialization
}

std::map<std::string, std::string> advance_actions_batches(
    const std::vector<std::map<std::string, std::string>>& requests, 
    const std::string& github_token,
    int deadline_seconds = 7200) {
    
    std::map<std::pair<int, int>, std::map<std::string, std::string>> active;
    for (const auto& item : requests) {
        if (item.count("runner_public_key")) {
            int run_id = std::stoi(item.at("run_id"));
            int run_attempt = std::stoi(item.at("run_attempt"));
            active[{run_id, run_attempt}] = item;
        }
    }
    
    int failed = 0;
    if (active.empty()) {
        return {{"failed", "0"}, {"pending", "0"}};
    }
    
    auto start_time = std::chrono::steady_clock::now();
    auto deadline = start_time + std::chrono::seconds(deadline_seconds);
    auto rediscover_at = start_time + std::chrono::seconds(120);
    
    while (!active.empty() && std::chrono::steady_clock::now() < deadline) {
        for (auto it = active.begin(); it != active.end();) {
            auto key = it->first;
            auto request = it->second;
            
            try {
                std::string outcome = tick_actions_batch(request, github_token);
                if (outcome == "delivered") {
                    it = active.erase(it);
                    LOG.info("Projects-Auftrag %d/%d: Ergebnis bereit", key.first, key.second);
                } else {
                    ++it;
                }
            } catch (...) {
                it = active.erase(it);
                failed++;
                LOG.warning("Projects-Auftrag %d/%d: Verarbeitung offen", key.first, key.second);
            }
        }
        
        if (!active.empty() && std::chrono::steady_clock::now() >= rediscover_at) {
            try {
                auto current_requests = discover_actions_requests(github_token);
                std::set<std::pair<int, int>> current_keys;
                for (const auto& x : current_requests) {
                    current_keys.insert({std::stoi(x.at("run_id")), std::stoi(x.at("run_attempt"))});
                }
                
                for (auto it = active.begin(); it != active.end();) {
                    if (current_keys.find(it->first) == current_keys.end()) {
                        it = active.erase(it);
                    } else {
                        ++it;
                    }
                }
            } catch (...) {
                return {{"failed", std::to_string(failed + 1)}, {"pending", std::to_string(active.size())}};
            }
            rediscover_at = std::chrono::steady_clock::now() + std::chrono::seconds(120);
        }
        
        if (!active.empty()) {
            std::this_thread::sleep_for(std::chrono::seconds(5));
        }
    }
    
    return {{"failed", std::to_string(failed)}, {"pending", std::to_string(active.size())}};
}

int main() {
    try {
        configure_logging();
        fs::create_directories(WORKSPACE / "db");
        std::string lock_path = WORKSPACE / "db" / "abstractions-observer.lock";
        
        int fd = open(lock_path.c_str(), O_CREAT | O_RDWR, 0644);
        if (fd == -1) {
            throw std::runtime_error("Could not open lock file");
        }
        
        if (flock(fd, LOCK_EX | LOCK_NB) == -1) {
            LOG.info("Observer bereits aktiv; weiterer Lauf uebersprungen");
            std::cout << "{\"status\": \"skipped\", \"reason\": \"already_running\"}" << std::endl;
            close(fd);
            return 0;
        }
        
        int recovered = reconcile_abandoned_runs();
        if (recovered > 0) {
            LOG.warning("Observer: %d verwaiste Laufbelege als unterbrochen markiert", recovered);
        }
        
        std::string run_id = "uuid_placeholder"; // Would use proper UUID generation
        record_run(run_id, "running");
        LOG.info("Observer-Lauf gestartet id=%s", run_id.c_str());
        
        try {
            // begin_summary(run_id); // From linear_reporter
            auto summary = run_once();
            std::string status = !summary["errors"].empty() ? "partial" : "completed";
            record_run(run_id, status, "{}"); // Would serialize summary properly
            LOG.info("Observer-Lauf beendet id=%s status=%s", run_id.c_str(), status.c_str());
            std::cout << "{\"run_id\": \"" << run_id << "\", \"status\": \"" << status << "\"}" << std::endl;
        } catch (const std::exception& error) {
            record_run(run_id, "failed", "{\"error_type\": \"" + std::string(typeid(error).name()) + "\"}");
            LOG.error("Observer-Lauf fehlgeschlagen id=%s error=%s", run_id.c_str(), typeid(error).name());
            std::cout << "{\"run_id\": \"" << run_id << "\", \"status\": \"failed\"}" << std::endl;
            throw;
        }
        
        close(fd);
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }
    
    return 0;
}
