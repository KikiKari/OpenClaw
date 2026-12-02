// abstraction-provenance: {"artifact_sha256": "cfaa59ebec64f0380728ffd7986b5ab8bc06bc02281fa871ca1306a94ca617dd", "source_sha256": "f33feebe4dabe04351b324235b781146d07d5be8d440981249c7bee83dc6d768", "target_language": "cpp"}
// batch_results.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_results.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <string>
#include <vector>
#include <map>
#include <stdexcept>
#include <sstream>
#include <iomanip>
#include <openssl/sha.h>
#include <nlohmann/json.hpp>

using json = nlohmann::json;

// Forward declarations
void validate_jobs(const std::vector<json>& jobs, int count);

std::string sha256_hex(const std::string& data) {
    unsigned char hash[SHA256_DIGEST_LENGTH];
    SHA256_CTX sha256;
    SHA256_Init(&sha256);
    SHA256_Update(&sha256, data.c_str(), data.size());
    SHA256_Final(hash, &sha256);
    
    std::stringstream ss;
    for(int i = 0; i < SHA256_DIGEST_LENGTH; i++) {
        ss << std::hex << std::setw(2) << std::setfill('0') << (int)hash[i];
    }
    return ss.str();
}

std::string canonical(const json& value) {
    std::string dumped = value.dump(-1, ' ', false, nlohmann::detail::error_handler_t::strict);
    // Note: JSON library handles sorting keys automatically when serializing
    return dumped;
}

std::string build(const json& manifest, const std::vector<json>& records) {
    validate_jobs(manifest.at("jobs"), manifest.at("count"));
    
    if (records.size() != manifest.at("jobs").size()) {
        throw std::invalid_argument("batch result count mismatch");
    }
    
    std::vector<json> outputs;
    
    auto jobs = manifest.at("jobs");
    for (size_t i = 0; i < jobs.size(); ++i) {
        auto request = jobs[i];
        auto record = records[i];
        
        if (!record.is_object() || 
            (record.find("status") == record.end()) ||
            (record.at("status") != "completed" && record.at("status") != "failed")) {
            throw std::invalid_argument("batch has unresolved jobs");
        }
        
        if (record.find("released") == record.end() || !record.at("released").is_boolean() || 
            record.at("released") != true) {
            throw std::invalid_argument("batch has unconfirmed releases");
        }
        
        json job = (record.find("job") != record.end()) ? record.at("job") : json::object();
        
        if ((job.find("job_id") == job.end() || job.at("job_id") != request.at("job_id")) ||
            (job.find("source_sha256") == job.end() || job.at("source_sha256") != request.at("source_sha256")) ||
            (job.find("source_language") == job.end() || job.at("source_language") != request.at("source_language")) ||
            (job.find("target_language") == job.end() || job.at("target_language") != request.at("target_language"))) {
            throw std::invalid_argument("result does not match request");
        }
        
        json entry = {
            {"job_id", request.at("job_id")},
            {"source_sha256", request.at("source_sha256")},
            {"target_language", request.at("target_language")},
            {"status", record.at("status")}
        };
        
        if (record.at("status") == "completed") {
            json result = (record.find("result") != record.end()) ? record.at("result") : json::object();
            
            if (result.find("status") == result.end() || result.at("status") != "ok") {
                throw std::invalid_argument("invalid node result");
            }
            
            if (result.find("code") == result.end() || !result.at("code").is_string()) {
                throw std::invalid_argument("invalid node result");
            }
            
            std::string code = result.at("code");
            if (code.empty() || code.find_first_not_of(" \t\n\r\f\v") == std::string::npos) {
                throw std::invalid_argument("invalid node result");
            }
            
            if ((job.find("job_id") == job.end() || result.find("job_id") == result.end() || 
                 result.at("job_id") != job.at("job_id")) ||
                (job.find("target_language") == job.end() || result.find("target_language") == result.end() || 
                 result.at("target_language") != job.at("target_language")) ||
                (job.find("selected_node") == job.end() || result.find("selected_node") == result.end() || 
                 result.at("selected_node") != job.at("selected_node"))) {
                throw std::invalid_argument("invalid node result");
            }
            
            entry["code"] = code;
            entry["code_sha256"] = sha256_hex(code);
            entry["selected_node"] = job.at("selected_node");
            entry["attempt_id"] = job.at("attempt_id");
        }
        
        outputs.push_back(entry);
    }
    
    json value = {
        {"version", 1},
        {"run_id", manifest.at("run_id")},
        {"run_attempt", manifest.at("run_attempt")},
        {"workflow_sha", manifest.at("workflow_sha")},
        {"results", outputs}
    };
    
    return canonical(value);
}

json verify(const std::string& data, const json& manifest) {
    if (data.size() > 100 * 1024 * 1024) {
        throw std::invalid_argument("invalid result envelope size");
    }
    
    validate_jobs(manifest.at("jobs"), manifest.at("count"));
    
    json value;
    try {
        value = json::parse(data);
    } catch (...) {
        throw std::invalid_argument("invalid result envelope");
    }
    
    if (!value.is_object() || 
        !(value.contains("version") && value.contains("run_id") && 
          value.contains("run_attempt") && value.contains("workflow_sha") && 
          value.contains("results"))) {
        throw std::invalid_argument("invalid result envelope");
    }
    
    if (value.at("version") != 1 || 
        value.at("run_id") != manifest.at("run_id") || 
        value.at("run_attempt") != manifest.at("run_attempt") || 
        value.at("workflow_sha") != manifest.at("workflow_sha")) {
        throw std::invalid_argument("result run mismatch");
    }
    
    auto results = value.at("results");
    if (!results.is_array() || results.size() != manifest.at("jobs").size()) {
        throw std::invalid_argument("result count mismatch");
    }
    
    auto jobs = manifest.at("jobs");
    for (size_t i = 0; i < jobs.size(); ++i) {
        auto expected = jobs[i];
        auto actual = results[i];
        
        if (!actual.is_object() || 
            actual.at("job_id") != expected.at("job_id") || 
            actual.at("source_sha256") != expected.at("source_sha256") || 
            actual.at("target_language") != expected.at("target_language")) {
            throw std::invalid_argument("result identity mismatch");
        }
        
        if (actual.at("status") == "failed") {
            if (!(actual.size() == 4 && 
                  actual.contains("job_id") && 
                  actual.contains("source_sha256") && 
                  actual.contains("target_language") && 
                  actual.contains("status"))) {
                throw std::invalid_argument("invalid failed result");
            }
        } else if (actual.at("status") == "completed") {
            if (!(actual.contains("job_id") && 
                  actual.contains("source_sha256") && 
                  actual.contains("target_language") && 
                  actual.contains("status") && 
                  actual.contains("code") && 
                  actual.contains("code_sha256") && 
                  actual.contains("selected_node") && 
                  actual.contains("attempt_id"))) {
                throw std::invalid_argument("invalid completed result");
            }
            
            if (!actual.at("code").is_string() || 
                !actual.at("selected_node").is_string() || 
                !actual.at("attempt_id").is_string()) {
                throw std::invalid_argument("invalid result content");
            }
            
            std::string code = actual.at("code");
            if (code.empty() || code.find_first_not_of(" \t\n\r\f\v") == std::string::npos) {
                throw std::invalid_argument("invalid result content");
            }
            
            std::string computed_hash = sha256_hex(code);
            if (computed_hash != actual.at("code_sha256")) {
                throw std::invalid_argument("invalid result content");
            }
            
            if (actual.at("selected_node").get<std::string>().empty() || 
                actual.at("attempt_id").get<std::string>().empty()) {
                throw std::invalid_argument("invalid result content");
            }
        } else {
            throw std::invalid_argument("nonterminal result");
        }
    }
    
    return value;
}
