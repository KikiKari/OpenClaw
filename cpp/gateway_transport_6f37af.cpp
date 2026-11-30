// abstraction-provenance: {"artifact_sha256": "f7cbbe51d081073d0530bc1d32ed2d08ab8326e8aabbcfa534e46e22e62d7474", "source_sha256": "6f37af17fe377136e402f0aac2f480c9111ea1ae62877a98194b7e77c1f4a3e1", "target_language": "cpp"}
// gateway_transport.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/gateway_transport.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

#include <chrono>
#include <exception>
#include <fstream>
#include <functional>
#include <iomanip>
#include <iostream>
#include <map>
#include <memory>
#include <mutex>
#include <nlohmann/json.hpp>
#include <random>
#include <regex>
#include <sstream>
#include <string>
#include <thread>
#include <unordered_set>

using json = nlohmann::json;

// Forward declarations
class TransportUnresolved : public std::runtime_error {
public:
    explicit TransportUnresolved(const std::string& msg) : std::runtime_error(msg) {}
};

const std::unordered_set<std::string> FAILURE_REASONS = {
    "provider_billing", "provider_authentication", "provider_permission",
    "provider_rate_limit", "provider_invalid_request", "provider_model_unavailable", "provider_server_error",
    "provider_timeout", "provider_transport", "provider_invalid_response", "provider_http_error",
    "provider_response_too_large", "provider_invalid_json", "provider_missing_fields",
    "provider_incomplete_finish", "provider_empty_content", "provider_usage_limit",
    "worker_failed", "worker_input_or_system", "worker_invalid_job", "worker_node_mismatch",
    "worker_credential_missing", "worker_invalid_settings", "worker_response_too_large", "worker_exit_nonzero",
    "worker_unavailable", "worker_job_already_admitted", "worker_capacity", "node_process_restarted",
    "worker_invalid_response", "source_correction_unsupported", "source_correction_source_hash_mismatch",
    "source_correction_corrected_hash_mismatch", "source_correction_rejected"
};

std::string failure_reason(const json& status) {
    if (!status.is_object()) return "unspecified";
    auto reason_it = status.find("reason");
    if (reason_it == status.end() || !reason_it->is_string()) return "unspecified";
    const std::string& reason = reason_it->get<std::string>();
    if (FAILURE_REASONS.find(reason) != FAILURE_REASONS.end()) {
        return reason;
    }
    return "unspecified";
}

std::vector<json> safe_diagnostics(const json& status) {
    std::vector<json> result;
    if (!status.is_object()) return result;
    
    auto diagnostics_it = status.find("diagnostics");
    if (diagnostics_it == status.end() || !diagnostics_it->is_array()) return result;
    
    const std::regex model_regex("[A-Za-z0-9_.:/-]{1,160}");
    
    size_t count = 0;
    for (const auto& item : diagnostics_it->get_ref<const json::array_t&>()) {
        if (count >= 48) break;
        if (!item.is_object()) continue;
        
        auto model_it = item.find("model");
        auto provider_it = item.find("provider");
        auto reason_it = item.find("reason");
        
        if (model_it == item.end() || !model_it->is_string() ||
            provider_it == item.end() || !provider_it->is_string() ||
            reason_it == item.end() || !reason_it->is_string()) {
            continue;
        }
        
        const std::string& model = model_it->get<std::string>();
        const std::string& provider = provider_it->get<std::string>();
        const std::string& reason = reason_it->get<std::string>();
        
        if (!std::regex_match(model, model_regex)) continue;
        if (provider != "openai" && provider != "openrouter" && provider != "ollama" && provider != "docker") continue;
        if (FAILURE_REASONS.find(reason) == FAILURE_REASONS.end()) continue;
        
        json detail;
        detail["model"] = model;
        detail["provider"] = provider;
        detail["reason"] = reason;
        
        auto code_it = item.find("http_status");
        if (code_it != item.end() && code_it->is_number_integer()) {
            int code = code_it->get<int>();
            if (code >= 100 && code <= 599) {
                detail["http_status"] = code;
            }
        }
        
        result.push_back(detail);
        count++;
    }
    
    return result;
}

void log_diagnostics(const std::string& node, const json& status) {
    static const std::unordered_set<std::string> valid_nodes = {"node1", "node2", "node3", "node4", "node5", "node6"};
    if (valid_nodes.find(node) == valid_nodes.end()) return;
    
    auto diagnostics = safe_diagnostics(status);
    for (const auto& item : diagnostics) {
        std::cerr << "provider_detail node=" << node 
                  << " model=" << item["model"].get<std::string>()
                  << " provider=" << item["provider"].get<std::string>()
                  << " reason=" << item["reason"].get<std::string>()
                  << " http=" << (item.contains("http_status") ? std::to_string(item["http_status"].get<int>()) : "0")
                  << std::endl;
    }
}

std::string gateway_token() {
    // Check environment variable first
    const char* env_token = std::getenv("OPENCLAW_GATEWAY_TOKEN");
    if (env_token && strlen(env_token) > 0) {
        std::string token(env_token);
        token.erase(0, token.find_first_not_of(" \t\n\r\f\v"));
        token.erase(token.find_last_not_of(" \t\n\r\f\v") + 1);
        if (!token.empty()) {
            return token;
        }
    }
    
    // Try reading from config file
    std::string config_path_str;
    const char* config_env = std::getenv("OPENCLAW_CONFIG_PATH");
    if (config_env) {
        config_path_str = config_env;
    } else {
        config_path_str = std::getenv("HOME");
        config_path_str += "/.openclaw/openclaw.json";
    }
    
    try {
        std::ifstream file(config_path_str);
        if (file.is_open()) {
            json config;
            file >> config;
            
            if (config.contains("gateway") && config["gateway"].contains("auth") && 
                config["gateway"]["auth"].contains("token")) {
                std::string token = config["gateway"]["auth"]["token"];
                if (token.substr(0, 2) != "${") {
                    token.erase(0, token.find_first_not_of(" \t\n\r\f\v"));
                    token.erase(token.find_last_not_of(" \t\n\r\f\v") + 1);
                    return token;
                }
            }
        }
    } catch (...) {
        // Ignore errors and return empty string
    }
    
    return "";
}

class GatewayTransport {
private:
    json& state_;
    std::function<void(const json&)> save_;
    std::string url_;
    std::string token_;
    int timeout_;
    int interval_;
    std::function<json(const std::string&, const std::string&)> http_post_;
    std::function<double()> clock_;
    std::function<void(int)> sleep_;
    
    json _request(const std::string& node, const json& request, const std::string& device_id = "") {
        json payload_data;
        payload_data["node"] = node;
        if (!device_id.empty()) {
            payload_data["device_id"] = device_id;
        }
        payload_data["request"] = request;
        
        std::string payload = payload_data.dump();
        
        try {
            json result = http_post_(url_, payload);
            
            if (!result.contains("result")) {
                throw std::runtime_error("invalid gateway response");
            }
            
            if (!device_id.empty() && result.contains("device_id") && 
                result["device_id"].get<std::string>() != device_id) {
                throw std::runtime_error("gateway device identity mismatch");
            }
            
            return result["result"];
        } catch (const std::exception& e) {
            throw TransportUnresolved("Gateway request failed: " + std::string(e.what()));
        }
    }
    
    void _release(const json& original, json& entry) {
        if (entry.contains("released") && entry["released"].get<bool>()) {
            return;
        }
        
        try {
            json result = _request(
                original.at("selected_node").get<std::string>(),
                {
                    {"operation", "release"},
                    {"job_id", original.at("job_id")},
                    {"attempt_id", original.at("attempt_id")}
                },
                original.at("selected_device_id").get<std::string>()
            );
            
            if (result.is_object() && result.contains("status") && 
                result["status"] == "released" &&
                result.value("job_id", "") == original.value("job_id", "") &&
                result.value("attempt_id", "") == original.value("attempt_id", "") &&
                result.value("selected_node", "") == original.value("selected_node", "") &&
                result.value("target_language", "") == original.value("target_language", "")) {
                
                entry["released"] = true;
                save_(state_);
            }
        } catch (const TransportUnresolved&) {
            // Retry cleanup later; the result is durable in manager state.
            return;
        }
    }

public:
    GatewayTransport(json& state, 
                      std::function<void(const json&)> save,
                      const std::string& url,
                      const std::string& token,
                      int timeout = 3900,
                      int interval = 3,
                      std::function<json(const std::string&, const std::string&)> http_post = nullptr,
                      std::function<double()> clock = []() { 
                          return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count(); 
                      },
                      std::function<void(int)> sleep = [](int seconds) { std::this_thread::sleep_for(std::chrono::seconds(seconds)); })
        : state_(state), save_(save), url_(url), token_(token), 
          timeout_(timeout), interval_(interval), http_post_(http_post), 
          clock_(clock), sleep_(sleep) {
        
        // Validate URL
        if (url.find("http://") != 0 && url.find("https://") != 0) {
            throw std::invalid_argument("invalid Gateway URL");
        }
        
        // Additional URL validation would go here
        
        if (token.empty() || timeout <= 0 || interval <= 0) {
            throw std::invalid_argument("Gateway token and positive timeouts required");
        }
    }
    
    json available() {
        json result = _request("node1", {{"operation", "availability"}});
        if (!result.is_object()) {
            throw TransportUnresolved("invalid node availability");
        }
        return result;
    }
    
    void release_pending() {
        if (!state_.contains("auftraege") || !state_["auftraege"].is_object()) {
            return;
        }
        
        for (auto& [key, entry] : state_["auftraege"].items()) {
            if (entry.is_object() && 
                entry.contains("status") && 
                (entry["status"] == "completed" || entry["status"] == "rejected" || entry["status"] == "failed") &&
                entry.contains("job") && entry["job"].is_object()) {
                _release(entry["job"], entry);
            }
        }
    }
    
    void reject(json& job, const std::string& reason) {
        if (!job.contains("source_sha256") || !job.contains("target_language")) {
            return;
        }
        
        std::string key = job["source_sha256"].get<std::string>() + ":" + job["target_language"].get<std::string>();
        
        if (!state_.contains("auftraege") || !state_["auftraege"].contains(key)) {
            return;
        }
        
        json& entry = state_["auftraege"][key];
        if (!entry.is_object() || !entry.contains("status") || entry["status"] != "completed") {
            return;
        }
        
        if (!entry.contains("job") || !entry["job"].is_object() || 
            !entry["job"].contains("attempt_id") || !job.contains("attempt_id") ||
            entry["job"]["attempt_id"] != job["attempt_id"]) {
            throw TransportUnresolved("rejected attempt identity mismatch");
        }
        
        entry["status"] = "rejected";
        entry["validation_error"] = reason.substr(0, 500);
        save_(state_);
    }
    
    json operator()(json& job) {
        if (!job.contains("source_sha256") || !job.contains("target_language") || !job.contains("selected_device_id")) {
            throw std::invalid_argument("missing source identity");
        }
        
        std::string key = job["source_sha256"].get<std::string>() + ":" + job["target_language"].get<std::string>();
        
        if (!state_.contains("auftraege")) {
            state_["auftraege"] = json::object();
        }
        
        json& entries = state_["auftraege"];
        json* entry_ptr = nullptr;
        
        if (entries.contains(key)) {
            entry_ptr = &entries[key];
        }
        
        bool fresh = false;
        json* entry = entry_ptr;
        
        // Placeholder for can_retry_failed function - needs implementation
        bool next_phase = false; // This should call can_retry_failed(entry, job.get('model_phase'))
        
        if (entry && entry->is_object() && 
            (entry->value("status", "") == "rejected" || next_phase)) {
            _release((*entry)["job"], *entry);
            
            if (!entry->value("released", false)) {
                throw TransportUnresolved("previous attempt release is unresolved");
            }
            
            json previous = *entry;
            json original = job;
            original["attempt_id"] = generate_uuid();
            
            json new_entry;
            new_entry["job"] = original;
            new_entry["status"] = "submitted";
            
            if (previous.contains("previous_attempts") && previous["previous_attempts"].is_array()) {
                new_entry["previous_attempts"] = previous["previous_attempts"];
            } else {
                new_entry["previous_attempts"] = json::array();
            }
            
            json prev_attempt;
            prev_attempt["job_id"] = previous["job"].value("job_id", "");
            prev_attempt["attempt_id"] = previous["job"].value("attempt_id", "");
            prev_attempt["selected_node"] = previous["job"].value("selected_node", "");
            prev_attempt["status"] = previous.value("status", "");
            prev_attempt["model_phase"] = previous["job"].value("model_phase", "");
            prev_attempt["validation_error"] = previous.value("validation_error", "");
            
            new_entry["previous_attempts"].push_back(prev_attempt);
            
            (*entry) = new_entry;
            save_(state_);
            fresh = true;
        } else {
            fresh = (entry == nullptr);
        }
        
        if (entry == nullptr) {
            json original = job;
            original["attempt_id"] = generate_uuid();
            
            json new_entry;
            new_entry["job"] = original;
            new_entry["status"] = "submitted";
            
            entries[key] = new_entry;
            save_(state_);
            entry = &entries[key];
        }
        
        json& original = (*entry)["job"];
        for (const auto& item : original.items()) {
            job[item.key()] = item.value();
        }
        
        if (entry->contains("response") && !entry->at("response").is_null()) {
            _release(original, *entry);
            return entry->at("response");
        }
        
        if (entry->value("status", "") == "failed") {
            throw TransportUnresolved("attempt requires reconciliation");
        }
        
        json status;
        if (fresh) {
            try {
                status = _request(
                    original.at("selected_node").get<std::string>(),
                    {
                        {"operation", "execute"},
                        {"job", original}
                    },
                    original.at("selected_device_id").get<std::string>()
                );
            } catch (const TransportUnresolved&) {
                // The request may have been accepted. Query, never resend.
            }
        }
        
        double deadline = clock_() + timeout_;
        while (true) {
            if (status.is_null()) {
                status = _request(
                    original.at("selected_node").get<std::string>(),
                    {
                        {"operation", "status"},
                        {"job_id", original.at("job_id")},
                        {"attempt_id", original.at("attempt_id")}
                    },
                    original.at("selected_device_id").get<std::string>()
                );
            }
            
            if (!status.is_object()) {
                throw TransportUnresolved("attempt is not known by the node");
            }
            
            if (status.value("job_id", "") != original.value("job_id", "") ||
                status.value("attempt_id", "") != original.value("attempt_id", "") ||
                status.value("selected_node", "") != original.value("selected_node", "") ||
                status.value("target_language", "") != original.value("target_language", "")) {
                throw TransportUnresolved("status identity mismatch");
            }
            
            std::string state = status.value("status", "");
            if (state == "completed") {
                json response = status.value("response", json());
                if (!response.is_object() || 
                    response.value("status", "") != "ok" ||
                    response.value("job_id", "") != original.value("job_id", "") ||
                    response.value("selected_node", "") != original.value("selected_node", "") ||
                    response.value("target_language", "") != original.value("target_language", "") ||
                    !response.contains("code") || !response["code"].is_string() || 
                    response["code"].get<std::string>().empty()) {
                    throw TransportUnresolved("invalid translation result");
                }
                
                (*entry)["response"] = response;
                (*entry)["status"] = "completed";
                save_(state_);
                log_diagnostics(original.value("selected_node", ""), response);
                _release(original, *entry);
                return response;
            }
            
            if (state == "failed" || state == "unknown") {
                (*entry)["status"] = state;
                (*entry)["failure_reason"] = failure_reason(status);
                (*entry)["diagnostics"] = safe_diagnostics(status);
                
                if (state == "failed") {
                    auto now = std::chrono::system_clock::now();
                    auto duration = now.time_since_epoch();
                    auto seconds = std::chrono::duration_cast<std::chrono::seconds>(duration).count();
                    (*entry)["failed_at"] = static_cast<double>(seconds);
                }
                
                save_(state_);
                log_diagnostics(original.value("selected_node", ""), status);
                
                if (state == "failed") {
                    _release(original, *entry);
                }
                
                throw TransportUnresolved("worker_" + state + ":" + entry->value("failure_reason", "unspecified"));
            }
            
            if (state != "running" || clock_() >= deadline) {
                throw TransportUnresolved("attempt is unresolved");
            }
            
            sleep_(interval_);
            status = json();
        }
    }
    
private:
    std::string generate_uuid() {
        static std::random_device rd;
        static std::mt19937 gen(rd());
        static std::uniform_int_distribution<> dis(0, 15);
        
        std::stringstream ss;
        ss << std::hex;
        for (int i = 0; i < 8; i++) ss << dis(gen);
        ss << "-";
        for (int i = 0; i < 4; i++) ss << dis(gen);
        ss << "-4";  // UUID version 4
        for (int i = 0; i < 3; i++) ss << dis(gen);
        ss << "-";
        ss << ((dis(gen) & 0x3) | 0x8);  // UUID variant
        for (int i = 0; i < 3; i++) ss << dis(gen);
        ss << "-";
        for (int i = 0; i < 12; i++) ss << dis(gen);
        
        return ss.str();
    }
};
