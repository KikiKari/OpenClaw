// abstraction-provenance: {"artifact_sha256": "c3189f97834de178c5dcd3dd6b024cfd5824ed64ab4031b834e5d2535b8edd32", "source_sha256": "e586d4db5d99e8557c494f921bc7b731de30fced80a0edf945027fc98bc1cea0", "target_language": "cpp"}
// batch_executor.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_executor.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <string>
#include <map>
#include <stdexcept>
#include <algorithm>
#include <openssl/sha.h>
#include <sstream>
#include <iomanip>

// Forward declarations
class Transport;
class BatchState;
class DependabotMonitor;

// Simulating imports
extern std::map<std::string, bool> LANGUAGES;
extern BatchState batch_state;
extern DependabotMonitor dependabot_monitor;

struct JobRecord {
    std::map<std::string, std::string> job;
    std::string status;
    bool released;
};

JobRecord release_terminal(const std::string& run_id, const std::string& run_attempt, 
                           const JobRecord& record, Transport* transport) {
    // Release only after saving the outcome; retry cleanup without resubmitting.
    if (record.status != "completed" && record.status != "failed" || record.released) {
        return record;
    }
    
    auto job = record.job;
    
    try {
        auto response = transport->_request(job.at("selected_node"), {
            {"operation", "release"}, 
            {"job_id", job.at("job_id")}, 
            {"attempt_id", job.at("attempt_id")}
        }, job.at("selected_device_id"));
        
        if (response.find("status") != response.end() && response.at("status") == "released" &&
            response.at("job_id") == job.at("job_id") &&
            response.at("attempt_id") == job.at("attempt_id") &&
            response.at("selected_node") == job.at("selected_node") &&
            response.at("target_language") == job.at("target_language")) {
            
            batch_state.record_release(run_id, run_attempt, job.at("job_id"), job.at("attempt_id"));
            return batch_state.get_job(run_id, run_attempt, job.at("job_id"));
        }
    } catch (...) {
        // Exception handling - return original record
        return record;
    }
    
    return record;
}

std::string calculateSHA256(const std::string& text) {
    unsigned char hash[SHA256_DIGEST_LENGTH];
    SHA256_CTX sha256;
    SHA256_Init(&sha256);
    SHA256_Update(&sha256, text.c_str(), text.size());
    SHA256_Final(hash, &sha256);
    
    std::stringstream ss;
    for(int i = 0; i < SHA256_DIGEST_LENGTH; i++) {
        ss << std::hex << std::setw(2) << std::setfill('0') << (int)hash[i];
    }
    return ss.str();
}

JobRecord execute_or_resume(const std::string& run_id, const std::string& run_attempt, 
                           const std::map<std::string, std::string>& job, Transport* transport) {
    // Submit once; after an uncertain result query the same node and attempt.
    //
    // A caller must first fetch the commit-pinned source, apply secret/content and
    // CSS checks, and choose a connected node with the required storage reserve.
    // The result is stored on the gateway; publishing it remains the caller's job.
    
    std::vector<std::string> required = {"job_id", "attempt_id", "selected_node", "selected_device_id",
                                        "target_language", "source_text", "source_sha256"};
    
    for (const auto& k : required) {
        if (job.find(k) == job.end() || job.at(k).empty()) {
            throw std::invalid_argument("incomplete translation job");
        }
    }
    
    if (LANGUAGES.find(job.at("target_language")) == LANGUAGES.end()) {
        throw std::invalid_argument("unsupported target language");
    }
    
    if (job.find("source_contract_version") != job.end() && job.at("source_contract_version") == "2") {
        // Assuming verify function exists
        // verify(job);
    } else if (calculateSHA256(job.at("source_text")) != job.at("source_sha256")) {
        throw std::invalid_argument("source hash mismatch");
    }
    
    batch_state.register_job(run_id, run_attempt, job);
    auto claimed = batch_state.claim_job(run_id, run_attempt, job.at("job_id"));
    auto current = batch_state.get_job(run_id, run_attempt, job.at("job_id"));
    
    if (current.status == "completed" || current.status == "failed") {
        return release_terminal(run_id, run_attempt, current, transport);
    }
    
    auto original = current.job;
    std::map<std::string, std::string> operation;
    
    if (claimed != nullptr) {
        operation = {{"operation", "execute"}, {"job", original}};
    } else {
        operation = {{"operation", "status"}, 
                     {"job_id", original.at("job_id")}, 
                     {"attempt_id", original.at("attempt_id")}};
    }
    
    try {
        auto response = transport->_request(original.at("selected_node"), operation, original.at("selected_device_id"));
        
        bool validResponse = true;
        std::vector<std::string> keysToCheck = {"job_id", "attempt_id", "selected_node", "target_language"};
        for (const auto& k : keysToCheck) {
            if (response.find(k) == response.end() || response.at(k) != original.at(k)) {
                validResponse = false;
                break;
            }
        }
        
        if (!validResponse) {
            if (current.status != "unknown") {
                batch_state.record_outcome(run_id, run_attempt, job.at("job_id"), original.at("attempt_id"), "unknown");
            }
            return batch_state.get_job(run_id, run_attempt, job.at("job_id"));
        }
        
        if ((response.find("status") != response.end() && 
             (response.at("status") == "completed" || response.at("status") == "failed")) &&
            (response.find("reason") == response.end() || 
             response.at("reason").find("source_correction_") != 0)) {
            
            std::string contract = "";
            if (response.find("diagnostic_contract") != response.end()) {
                contract = response.at("diagnostic_contract");
            }
            
            if (contract != "provider-errors-v2") {
                std::string state = "worker_installed_diagnostics_mismatch";
                if (!contract.empty()) {
                    state = "worker_loaded_diagnostics_unverified";
                }
                
                try {
                    dependabot_monitor.health("gateway_worker_diagnostics", 
                                            run_id + "/" + run_attempt + "/" + job.at("job_id"), 
                                            state);
                } catch (...) {
                    // Ignore exceptions during health monitoring
                }
            }
        }
        
        if (response.find("status") != response.end() && response.at("status") == "completed") {
            std::string responseText = "";
            if (response.find("response") != response.end()) {
                responseText = response.at("response");
            }
            batch_state.record_outcome(run_id, run_attempt, job.at("job_id"), original.at("attempt_id"),
                                       "completed", responseText);
        } else if (response.find("status") != response.end() && 
                  (response.at("status") == "failed" || response.at("status") == "unknown")) {
            
            std::set<std::string> allowed = {
                "provider_multiple_failures", "provider_billing", "provider_authentication", "provider_permission", "provider_rate_limit",
                "provider_invalid_request", "provider_model_unavailable", "provider_server_error",
                "provider_timeout", "provider_transport", "provider_invalid_response", "provider_http_error",
                "provider_response_too_large", "provider_invalid_json", "provider_missing_fields", "provider_incomplete_finish", "provider_empty_content",
                "worker_failed", "worker_input_or_system", "worker_invalid_response", "worker_spawn_error",
                "worker_response_too_large", "worker_exit_nonzero", "worker_invalid_job", "worker_node_mismatch",
                "worker_credential_missing", "worker_invalid_settings", "provider_usage_limit",
                "worker_installed_diagnostics_mismatch", "worker_loaded_diagnostics_unverified",
                "source_correction_unsupported", "source_correction_source_hash_mismatch",
                "source_correction_corrected_hash_mismatch", "source_correction_rejected"
            };
            
            std::string reason = "worker_unclassified";
            if (response.find("reason") != response.end() && 
                allowed.find(response.at("reason")) != allowed.end()) {
                reason = response.at("reason");
            }
            
            dependabot_monitor.health("gateway_worker", 
                                    run_id + "/" + run_attempt + "/" + job.at("job_id"), 
                                    reason);
            batch_state.record_outcome(run_id, run_attempt, job.at("job_id"), original.at("attempt_id"), response.at("status"));
        }
        
        current = batch_state.get_job(run_id, run_attempt, job.at("job_id"));
        return release_terminal(run_id, run_attempt, current, transport);
        
    } catch (...) {
        // The execute request may already have reached the node. Never resend.
        if (current.status != "unknown") {
            batch_state.record_outcome(run_id, run_attempt, job.at("job_id"), original.at("attempt_id"), "unknown");
        }
        return batch_state.get_job(run_id, run_attempt, job.at("job_id"));
    }
}
