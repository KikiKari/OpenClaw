// abstraction-provenance: {"artifact_sha256": "eaf2d2f42b8b1ac429c424b17166d8f99a5456625944ed02f347f241ec0cc7d2", "source_sha256": "8f8a6b0dbd6de6cd3061742d10bee7ff634605d694ceb987db9352d7c390268f", "target_language": "cpp"}
// actions_batch_service.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_service.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <map>
#include <vector>
#include <fstream>
#include <sstream>
#include <iomanip>
#include <openssl/sha.h>
#include <nlohmann/json.hpp>

// Forward declarations for dependencies
namespace batch_coordinator {
    std::vector<std::map<std::string, nlohmann::json>> process(const std::map<std::string, nlohmann::json>& manifest, 
                                                                const std::string& token, 
                                                                void* transport);
}

namespace batch_results {
    nlohmann::json build(const std::map<std::string, nlohmann::json>& manifest, 
                         const std::vector<std::map<std::string, nlohmann::json>>& records);
}

namespace secure_result_channel {
    std::string seal(const nlohmann::json& payload, 
                     const std::string& runner_public_key,
                     const std::map<std::string, std::string>& identity,
                     const std::string& signing_key_path);
}

namespace github_result_outbox {
    bool queued(const std::string& run_id, const std::string& attempt);
    bool deliver(const std::string& run_id, const std::string& attempt, const std::string& token);
    void put(const std::string& run_id, 
             const std::string& attempt, 
             const std::string& workflow_sha, 
             const std::string& envelope);
}

const std::string SCRIPTS = "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts";
const std::string SIGNING_KEY = "/home/openclaw/.ssh/id_ed25519_openclaw_admin";

std::string sha256(const std::string& data) {
    unsigned char hash[SHA256_DIGEST_LENGTH];
    SHA256_CTX sha256_ctx;
    SHA256_Init(&sha256_ctx);
    SHA256_Update(&sha256_ctx, data.c_str(), data.size());
    SHA256_Final(hash, &sha256_ctx);
    
    std::stringstream ss;
    for (int i = 0; i < SHA256_DIGEST_LENGTH; i++) {
        ss << std::hex << std::setw(2) << std::setfill('0') << static_cast<int>(hash[i]);
    }
    return ss.str();
}

std::map<std::string, std::string> request_identity(const std::map<std::string, nlohmann::json>& manifest) {
    nlohmann::json request_json = nlohmann::json::object();
    
    for (const auto& [key, value] : manifest) {
        if (key != "artifact_id") {
            request_json[key] = value;
        }
    }
    
    std::string encoded = request_json.dump();
    std::string request_sha256 = sha256(encoded);
    
    return {
        {"run_id", manifest.at("run_id")},
        {"run_attempt", manifest.at("run_attempt")},
        {"workflow_sha", manifest.at("workflow_sha")},
        {"request_sha256", request_sha256}
    };
}

void* gateway_transport() {
    // In C++, we would need to implement the actual transport logic here
    // This is a placeholder since the Python implementation uses dynamic imports
    return nullptr;
}

std::string tick(const std::map<std::string, nlohmann::json>& manifest, 
                 const std::string& token, 
                 void* transport = nullptr, 
                 const std::string& signing_key = SIGNING_KEY) {
    
    if (manifest.find("runner_public_key") == manifest.end()) {
        throw std::invalid_argument("request lacks authenticated-result public key");
    }
    
    std::string run_id = manifest.at("run_id");
    std::string attempt = manifest.at("run_attempt");
    
    if (github_result_outbox::queued(run_id, attempt)) {
        return github_result_outbox::deliver(run_id, attempt, token) ? "delivered" : "delivery_pending";
    }
    
    std::ifstream key_file(signing_key);
    if (!key_file.good()) {
        throw std::invalid_argument("gateway signing key unavailable");
    }
    key_file.close();
    
    auto records = batch_coordinator::process(manifest, token, transport ? transport : gateway_transport());
    
    bool all_completed_or_failed = true;
    for (const auto& record : records) {
        std::string status = record.at("status");
        if (status != "completed" && status != "failed") {
            all_completed_or_failed = false;
            break;
        }
    }
    
    if (!all_completed_or_failed) {
        return "running";
    }
    
    bool all_released = true;
    for (const auto& record : records) {
        if (!record.at("released").get<bool>()) {
            all_released = false;
            break;
        }
    }
    
    if (!all_released) {
        return "cleanup_pending";
    }
    
    auto payload = batch_results::build(manifest, records);
    auto identity = request_identity(manifest);
    
    std::string runner_public_key = manifest.at("runner_public_key");
    std::string envelope = secure_result_channel::seal(payload, runner_public_key, identity, signing_key);
    
    std::string workflow_sha = manifest.at("workflow_sha");
    github_result_outbox::put(run_id, attempt, workflow_sha, envelope);
    
    return github_result_outbox::deliver(run_id, attempt, token) ? "delivered" : "delivery_pending";
}
