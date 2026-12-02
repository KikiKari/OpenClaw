// abstraction-provenance: {"artifact_sha256": "f0b0e15da51b75052ea431c555b32cffea0d51610bd362ccb868d609dcdeaf7f", "source_sha256": "e843cb0fb721d8a2de8f646cc456a47b5220d369db6dfe06d65785cb0eb2f1a2", "target_language": "cpp"}
// actions_deadline_watchdog.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_deadline_watchdog.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <set>
#include <chrono>
#include <ctime>
#include <iomanip>
#include <sstream>
#include <map>
#include <algorithm>
#include <stdexcept>
#include <curl/curl.h>
#include <nlohmann/json.hpp>

using json = nlohmann::json;

const std::string BASE = "https://api.github.com/repos/KikiKari/Projects/actions";
const std::string WORKFLOW = "abstraktionen.yml";
const int MAX_AGE_SECONDS = 5 * 60 * 60;
const std::vector<std::string> ACTIVE = {"queued", "in_progress", "waiting", "pending"};

// Simple logger replacement
class Logger {
public:
    void warning(const std::string& msg, long rid, const std::string& status) {
        std::cout << "WARNING: " << msg << " run=" << rid << " status=" << status << std::endl;
    }
    
    void info(const std::string& msg, const std::string& value) {
        std::cout << "INFO: " << msg << " batch_wakeup=" << value << std::endl;
    }
    
    void error(const std::string& msg, const std::string& state, const std::string& type) {
        std::cout << "ERROR: " << msg << " state=" << state << " type=" << type << std::endl;
    }
};

Logger LOG;

struct CurlResponse {
    std::string data;
    long http_code;
};

size_t WriteCallback(void* contents, size_t size, size_t nmemb, std::string* userp) {
    size_t total_size = size * nmemb;
    userp->append((char*)contents, total_size);
    return total_size;
}

CurlResponse make_request(const std::string& url, const std::string& token, const std::string& method = "GET") {
    CURL* curl = curl_easy_init();
    CurlResponse response;
    
    if (curl) {
        struct curl_slist* headers = nullptr;
        std::string auth_header = "Authorization: Bearer " + token;
        std::string accept_header = "Accept: application/vnd.github+json";
        std::string user_agent = "User-Agent: openclaw-actions-deadline-watchdog";
        
        headers = curl_slist_append(headers, auth_header.c_str());
        headers = curl_slist_append(headers, accept_header.c_str());
        headers = curl_slist_append(headers, user_agent.c_str());
        
        curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
        curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &response.data);
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, 20L);
        
        if (method == "POST") {
            curl_easy_setopt(curl, CURLOPT_POST, 1L);
            curl_easy_setopt(curl, CURLOPT_POSTFIELDS, "");
        }
        
        CURLcode res = curl_easy_perform(curl);
        if (res != CURLE_OK) {
            curl_slist_free_all(headers);
            curl_easy_cleanup(curl);
            throw std::runtime_error("curl_error");
        }
        
        curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &response.http_code);
        curl_slist_free_all(headers);
        curl_easy_cleanup(curl);
        
        if (response.data.length() > 2000000) {
            throw std::runtime_error("response_too_large");
        }
    }
    
    return response;
}

json request_json(const std::string& url, const std::string& token, const std::string& method = "GET") {
    auto response = make_request(url, token, method);
    if (response.data.empty()) {
        return json::object();
    }
    return json::parse(response.data);
}

std::tm parse_iso_datetime(const std::string& iso_string) {
    std::tm tm = {};
    std::istringstream ss(iso_string);
    
    // Handle the format: 2023-01-01T12:00:00Z or 2023-01-01T12:00:00+00:00
    ss >> std::get_time(&tm, "%Y-%m-%dT%H:%M:%S");
    if (ss.fail()) {
        ss.clear();
        ss.str(iso_string);
        ss >> std::get_time(&tm, "%Y-%m-%dT%H:%M:%S%z");
    }
    
    return tm;
}

long get_timestamp(const std::tm& tm) {
    return std::mktime(const_cast<std::tm*>(&tm));
}

std::vector<std::pair<long, std::string>> poll(const std::string& token, 
                                               std::chrono::system_clock::time_point now = std::chrono::system_clock::now(),
                                               std::function<json(const std::string&, const std::string&)> request = request_json) {
    if (token.empty()) {
        throw std::invalid_argument("github_credential_missing");
    }
    
    auto now_time_t = std::chrono::system_clock::to_time_t(now);
    std::tm now_tm = *std::gmtime(&now_time_t);
    long now_timestamp = get_timestamp(now_tm);
    
    std::set<long> seen;
    std::vector<std::pair<long, std::string>> outcomes;
    
    for (const auto& status : ACTIVE) {
        for (int page = 1; page <= 100; ++page) {
            std::string url = BASE + "/workflows/" + WORKFLOW + "/runs?status=" + status + "&per_page=100&page=" + std::to_string(page);
            json data = request(url, token);
            
            if (!data.contains("workflow_runs") || !data["workflow_runs"].is_array()) {
                throw std::runtime_error("invalid_github_response");
            }
            
            auto runs = data["workflow_runs"];
            for (const auto& run : runs) {
                if (!run.contains("id") || !run.contains("created_at")) continue;
                
                long rid = run["id"];
                std::string created = run["created_at"];
                
                if (seen.find(rid) != seen.end()) continue;
                seen.insert(rid);
                
                try {
                    auto started_tm = parse_iso_datetime(created);
                    long started_timestamp = get_timestamp(started_tm);
                    long age = now_timestamp - started_timestamp;
                    
                    if (age < MAX_AGE_SECONDS) {
                        if ((status == "queued" || status == "waiting" || status == "pending") && age >= 3600) {
                            outcomes.push_back({rid, "workflow_queue_wait_long"});
                        }
                        
                        if (status == "in_progress") {
                            for (int job_page = 1; job_page <= 100; ++job_page) {
                                std::string job_url = BASE + "/runs/" + std::to_string(rid) + "/jobs?per_page=100&page=" + std::to_string(job_page);
                                json response = request(job_url, token);
                                
                                if (!response.contains("jobs") || !response["jobs"].is_array()) {
                                    throw std::runtime_error("invalid_github_response");
                                }
                                
                                auto jobs = response["jobs"];
                                for (const auto& job : jobs) {
                                    if (job.contains("steps") && job["steps"].is_array()) {
                                        for (const auto& step : job["steps"]) {
                                            if (step.contains("status") && step.contains("started_at") && step["status"] == "in_progress") {
                                                auto when_tm = parse_iso_datetime(step["started_at"]);
                                                long when_timestamp = get_timestamp(when_tm);
                                                long step_age = now_timestamp - when_timestamp;
                                                
                                                if (step_age >= 1800) {
                                                    if (step.contains("name") && step["name"] == "Gateway-Auftrag vorbereiten") {
                                                        outcomes.push_back({rid, "workflow_source_preparation_slow"});
                                                    } else if (step.contains("name") && step["name"] == "Ergebnis empfangen und pruefen") {
                                                        outcomes.push_back({rid, "workflow_gateway_result_wait_long"});
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                                
                                if (jobs.size() < 100) break;
                            }
                        }
                        continue;
                    }
                    
                    try {
                        request(BASE + "/runs/" + std::to_string(rid) + "/cancel", token, "POST");
                        std::string outcome_status = (status == "in_progress") ? 
                            "workflow_run_age_exceeded" : "workflow_queue_delay_exceeded";
                        outcomes.push_back({rid, outcome_status});
                    } catch (const std::exception& e) {
                        outcomes.push_back({rid, "cancel_failed"});
                    }
                } catch (const std::exception& e) {
                    continue;
                }
            }
            
            if (runs.size() < 100) break;
        }
    }
    
    return outcomes;
}

// Stub functions to match Python imports
namespace dependabot_monitor {
    void health(const std::string& service, const std::string& id, const std::string& status) {
        // Implementation would go here
    }
}

std::string wake(const std::string& token) {
    // Implementation would go here
    return "not_implemented";
}

std::string get_env_var(const std::string& name) {
    const char* value = std::getenv(name.c_str());
    return value ? std::string(value) : "";
}

int main() {
    curl_global_init(CURL_GLOBAL_DEFAULT);
    
    std::string token = get_env_var("GITHUB_TOKEN");
    if (token.empty()) {
        token = get_env_var("GH_TOKEN");
    }
    if (token.empty()) {
        token = get_env_var("GH_ACCESS_TOKEN");
    }
    
    try {
        auto results = poll(token);
        for (const auto& result : results) {
            LOG.warning("", result.first, result.second);
            dependabot_monitor::health("actions_watchdog", std::to_string(result.first), result.second);
        }
        
        LOG.info("batch_wakeup=", wake(token));
        dependabot_monitor::health("actions_watchdog", "global", "ok");
        
        curl_global_cleanup();
        return 0;
    } catch (const std::exception& e) {
        std::string state = "watchdog_unavailable";
        std::string error_type = typeid(e).name();
        
        if (std::string(e.what()) == "github_credential_missing") {
            state = "watchdog_github_auth_unavailable";
        }
        
        LOG.error("watchdog_failed", state, error_type);
        
        try {
            dependabot_monitor::health("actions_watchdog", "global", state);
        } catch (const std::exception&) {
            LOG.error("watchdog_health_unavailable", "", "");
        }
        
        curl_global_cleanup();
        return 1;
    }
}
