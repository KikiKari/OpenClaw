// abstraction-provenance: {"artifact_sha256": "3231a9723dbbc655c648ddd3cc551814a6fc9e8887328a50125904bbc319fb16", "source_sha256": "12c3ea0e67b1e873ac253df6f3f06d5ed42b603005d56186c531d8a5b0d7f377", "target_language": "cpp"}
// gateway_transport.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/gateway_transport.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <chrono>
#include <cstdlib>
#include <cstring>
#include <exception>
#include <fstream>
#include <functional>
#include <iostream>
#include <map>
#include <memory>
#include <mutex>
#include <random>
#include <sstream>
#include <string>
#include <thread>
#include <unordered_map>
#include <vector>

#include <curl/curl.h>
#include <json/json.h>

/** Gateway-authenticated transport with manager-owned attempt records.

An attempt is saved before submission. If its outcome is uncertain, subsequent
calls only query the same node and attempt; they do not submit it again.
*/

class TransportUnresolved : public std::runtime_error {
public:
    explicit TransportUnresolved(const std::string& msg) : std::runtime_error(msg) {}
};

std::string gateway_token() {
    /** Use the local Gateway credential without changing its configuration. */
    const char* env_token = std::getenv("OPENCLAW_GATEWAY_TOKEN");
    if (env_token && std::strlen(env_token) > 0) {
        std::string token(env_token);
        size_t start = token.find_first_not_of(" \t\n\r\f\v");
        size_t end = token.find_last_not_of(" \t\n\r\f\v");
        if (start != std::string::npos) {
            return token.substr(start, end - start + 1);
        }
        return "";
    }

    std::string config_path;
    const char* env_config_path = std::getenv("OPENCLAW_CONFIG_PATH");
    if (env_config_path) {
        config_path = env_config_path;
    } else {
        config_path = std::getenv("HOME") ? std::string(std::getenv("HOME")) + "/.openclaw/openclaw.json" : "";
    }

    if (config_path.empty()) {
        return "";
    }

    std::ifstream file(config_path);
    if (!file.is_open()) {
        return "";
    }

    Json::Value config;
    Json::Reader reader;
    if (!reader.parse(file, config)) {
        return "";
    }

    const Json::Value& gateway = config["gateway"];
    const Json::Value& auth = gateway["auth"];
    const Json::Value& token_value = auth["token"];

    if (token_value.isString()) {
        std::string token = token_value.asString();
        if (token.rfind("${", 0) != 0) {
            size_t start = token.find_first_not_of(" \t\n\r\f\v");
            size_t end = token.find_last_not_of(" \t\n\r\f\v");
            if (start != std::string::npos) {
                return token.substr(start, end - start + 1);
            }
        }
    }

    return "";
}

class GatewayTransport {
private:
    std::map<std::string, Json::Value>& state;
    std::function<void(const std::map<std::string, Json::Value>&)> save;
    std::string url;
    std::string token;
    int timeout;
    int interval;
    std::function<Json::Value(const std::string&, const Json::Value&)> opener;
    std::function<double()> clock;
    std::function<void(int)> sleep_func;

    static size_t WriteCallback(void* contents, size_t size, size_t nmemb, std::string* userp) {
        size_t total_size = size * nmemb;
        userp->append((char*)contents, total_size);
        return total_size;
    }

    Json::Value make_request(const std::string& node, const Json::Value& request_data, const Json::Value& device_id = Json::Value::null) {
        Json::Value payload_data;
        payload_data["node"] = node;
        if (!device_id.isNull()) {
            payload_data["device_id"] = device_id;
        }
        payload_data["request"] = request_data;

        Json::StreamWriterBuilder writer_builder;
        writer_builder["indentation"] = "";
        std::string payload = Json::writeString(writer_builder, payload_data);

        CURL* curl = curl_easy_init();
        if (!curl) {
            throw TransportUnresolved("Failed to initialize curl");
        }

        std::string read_buffer;
        struct curl_slist* headers = nullptr;
        headers = curl_slist_append(headers, ("Authorization: Bearer " + token).c_str());
        headers = curl_slist_append(headers, "Content-Type: application/json");

        curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
        curl_easy_setopt(curl, CURLOPT_POSTFIELDS, payload.c_str());
        curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &read_buffer);
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, (node == "node4") ? 150L : 40L);

        CURLcode res = curl_easy_perform(curl);
        long http_code = 0;
        curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &http_code);

        curl_slist_free_all(headers);
        curl_easy_cleanup(curl);

        if (res != CURLE_OK || http_code >= 400) {
            throw TransportUnresolved("Gateway request failed");
        }

        if (read_buffer.size() > 4000000) {
            throw TransportUnresolved("response too large");
        }

        Json::Value data;
        Json::Reader reader;
        if (!reader.parse(read_buffer, data) || !data.isObject() || !data.isMember("result")) {
            throw TransportUnresolved("invalid gateway response");
        }

        if (!device_id.isNull() && data.isMember("device_id") && data["device_id"] != device_id) {
            throw TransportUnresolved("gateway device identity mismatch");
        }

        return data["result"];
    }

    void release_attempt(const Json::Value& original, Json::Value& entry) {
        if (entry.get("released", Json::Value(false)).asBool()) {
            return;
        }

        try {
            Json::Value request_data;
            request_data["operation"] = "release";
            request_data["job_id"] = original["job_id"];
            request_data["attempt_id"] = original["attempt_id"];

            Json::Value result = make_request(
                original["selected_node"].asString(),
                request_data,
                original["selected_device_id"]
            );

            if (result.isObject() && 
                result.get("status", Json::Value()).asString() == "released" &&
                result.get("job_id", Json::Value()).asString() == original["job_id"].asString() &&
                result.get("attempt_id", Json::Value()).asString() == original["attempt_id"].asString() &&
                result.get("selected_node", Json::Value()).asString() == original["selected_node"].asString() &&
                result.get("target_language", Json::Value()).asString() == original["target_language"].asString()) {
                
                entry["released"] = true;
                save(state);
            }
        } catch (const TransportUnresolved&) {
            // Retry cleanup later; the result is durable in manager state.
            return;
        }
    }

public:
    GatewayTransport(
        std::map<std::string, Json::Value>& state_ref,
        std::function<void(const std::map<std::string, Json::Value>&)> save_func,
        const std::string& url_str,
        const std::string& token_str,
        int timeout_val = 3900,
        int interval_val = 3
    ) : state(state_ref), save(save_func), url(url_str), token(token_str), 
        timeout(timeout_val), interval(interval_val) {
        
        if (token.empty() || timeout <= 0 || interval <= 0) {
            throw std::invalid_argument("Gateway token and positive timeouts required");
        }

        // Parse URL and validate
        if (url.find("http://") != 0 && url.find("https://") != 0) {
            throw std::invalid_argument("invalid Gateway URL");
        }

        if (url.find("http://") == 0) {
            size_t start = url.find("://") + 3;
            size_t end = url.find("/", start);
            if (end == std::string::npos) end = url.length();
            std::string hostname = url.substr(start, end - start);
            
            if (hostname != "127.0.0.1" && hostname != "localhost" && hostname != "::1") {
                throw std::invalid_argument("unencrypted Gateway must use loopback");
            }
        }

        // Set default functions
        clock = []() { 
            auto now = std::chrono::steady_clock::now().time_since_epoch();
            return std::chrono::duration<double>(now).count();
        };
        
        sleep_func = [](int seconds) {
            std::this_thread::sleep_for(std::chrono::seconds(seconds));
        };
    }

    Json::Value available() {
        Json::Value request_data;
        request_data["operation"] = "availability";
        Json::Value result = make_request("node1", request_data);
        
        if (!result.isObject()) {
            throw TransportUnresolved("invalid node availability");
        }
        
        return result;
    }

    void release_pending() {
        if (state.find("auftraege") != state.end()) {
            Json::Value& auftraege = state["auftraege"];
            if (auftraege.isObject()) {
                for (const auto& key : auftraege.getMemberNames()) {
                    Json::Value& entry = auftraege[key];
                    if (entry.isObject() && 
                        (entry.get("status", Json::Value()).asString() == "completed" ||
                         entry.get("status", Json::Value()).asString() == "rejected" ||
                         entry.get("status", Json::Value()).asString() == "failed") &&
                        entry.isMember("job") && entry["job"].isObject()) {
                        
                        release_attempt(entry["job"], entry);
                    }
                }
            }
        }
    }

    void reject(Json::Value& job, const std::string& reason) {
        /** Record a completed response rejected by validation, before retrying it. */
        if (!job.isMember("source_sha256") || !job.isMember("target_language")) {
            return;
        }

        std::string key = job["source_sha256"].asString() + ":" + job["target_language"].asString();
        
        if (state.find("auftraege") != state.end() && state["auftraege"].isMember(key)) {
            Json::Value& entry = state["auftraege"][key];
            if (entry.isObject() && entry.get("status", Json::Value()).asString() == "completed") {
                if (entry.isMember("job") && entry["job"].isObject() && 
                    entry["job"].get("attempt_id", Json::Value()) != job.get("attempt_id", Json::Value())) {
                    throw TransportUnresolved("rejected attempt identity mismatch");
                }
                
                entry["status"] = "rejected";
                entry["validation_error"] = reason.substr(0, 500);
                save(state);
            }
        }
    }

    Json::Value operator()(Json::Value& job) {
        if (!job.isMember("source_sha256") || !job.isMember("target_language") || !job.isMember("selected_device_id")) {
            throw std::invalid_argument("missing source identity");
        }

        std::string key = job["source_sha256"].asString() + ":" + job["target_language"].asString();
        
        if (state.find("auftraege") == state.end()) {
            state["auftraege"] = Json::Value(Json::objectValue);
        }
        
        Json::Value& entries = state["auftraege"];
        Json::Value* entry_ptr = nullptr;
        
        if (entries.isMember(key)) {
            entry_ptr = &entries[key];
        }

        bool fresh = false;
        Json::Value original(Json::objectValue);
        
        if (entry_ptr && entry_ptr->isObject() && entry_ptr->get("status", Json::Value()).asString() == "rejected") {
            release_attempt((*entry_ptr)["job"], *entry_ptr);
            if (!entry_ptr->get("released", Json::Value(false)).asBool()) {
                throw TransportUnresolved("rejected attempt release is unresolved");
            }
            
            Json::Value previous = *entry_ptr;
            original = job;
            
            // Generate UUID-like string
            std::random_device rd;
            std::mt19937 gen(rd());
            std::uniform_int_distribution<> dis(0, 15);
            std::stringstream ss;
            ss << std::hex;
            for (int i = 0; i < 32; ++i) {
                if (i == 8 || i == 12 || i == 16 || i == 20) {
                    ss << "-";
                }
                ss << dis(gen);
            }
            original["attempt_id"] = ss.str();
            
            Json::Value new_entry(Json::objectValue);
            new_entry["job"] = original;
            new_entry["status"] = "submitted";
            
            Json::Value previous_attempts(Json::arrayValue);
            if (previous.isMember("previous_attempts") && previous["previous_attempts"].isArray()) {
                previous_attempts = previous["previous_attempts"];
            }
            
            Json::Value attempt_info(Json::objectValue);
            if (previous.isMember("job") && previous["job"].isObject()) {
                attempt_info["job_id"] = previous["job"].get("job_id", Json::Value());
                attempt_info["attempt_id"] = previous["job"].get("attempt_id", Json::Value());
                attempt_info["selected_node"] = previous["job"].get("selected_node", Json::Value());
            }
            attempt_info["validation_error"] = previous.get("validation_error", Json::Value());
            previous_attempts.append(attempt_info);
            
            new_entry["previous_attempts"] = previous_attempts;
            entries[key] = new_entry;
            save(state);
            fresh = true;
        } else {
            fresh = (entry_ptr == nullptr);
        }

        if (entry_ptr == nullptr) {
            original = job;
            
            // Generate UUID-like string
            std::random_device rd;
            std::mt19937 gen(rd());
            std::uniform_int_distribution<> dis(0, 15);
            std::stringstream ss;
            ss << std::hex;
            for (int i = 0; i < 32; ++i) {
                if (i == 8 || i == 12 || i == 16 || i == 20) {
                    ss << "-";
                }
                ss << dis(gen);
            }
            original["attempt_id"] = ss.str();
            
            Json::Value new_entry(Json::objectValue);
            new_entry["job"] = original;
            new_entry["status"] = "submitted";
            entries[key] = new_entry;
            entry_ptr = &entries[key];
            
            // If this write fails there must be no remote submission.
            save(state);
        }

        original = (*entry_ptr)["job"];
        
        // The dispatcher verifies the job object after transport returns.
        for (const auto& member : original.getMemberNames()) {
            job[member] = original[member];
        }

        if ((*entry_ptr).isMember("response")) {
            release_attempt(original, *entry_ptr);
            return (*entry_ptr)["response"];
        }

        if ((*entry_ptr).get("status", Json::Value()).asString() == "failed") {
            throw TransportUnresolved("attempt requires reconciliation");
        }

        Json::Value status(Json::nullValue);
        if (fresh) {
            try {
                Json::Value request_data(Json::objectValue);
                request_data["operation"] = "execute";
                request_data["job"] = original;
                status = make_request(
                    original["selected_node"].asString(),
                    request_data,
                    original["selected_device_id"]
                );
            } catch (const TransportUnresolved&) {
                // The request may have been accepted. Query, never resend.
            }
        }

        double deadline = clock() + timeout;
        while (true) {
            if (status.isNull()) {
                Json::Value request_data(Json::objectValue);
                request_data["operation"] = "status";
                request_data["job_id"] = original["job_id"];
                request_data["attempt_id"] = original["attempt_id"];
                
                status = make_request(
                    original["selected_node"].asString(),
                    request_data,
                    original["selected_device_id"]
                );
            }

            if (!status.isObject()) {
                throw TransportUnresolved("attempt is not known by the node");
            }

            if (status.get("job_id", Json::Value()).asString() != original["job_id"].asString() ||
                status.get("attempt_id", Json::Value()).asString() != original["attempt_id"].asString() ||
                status.get("selected_node", Json::Value()).asString() != original["selected_node"].asString() ||
                status.get("target_language", Json::Value()).asString() != original["target_language"].asString()) {
                throw TransportUnresolved("status identity mismatch");
            }

            std::string state_str = status.get("status", Json::Value()).asString();
            if (state_str == "completed") {
                Json::Value response = status.get("response", Json::Value());
                if (!response.isObject() || 
                    response.get("status", Json::Value()).asString() != "ok" ||
                    response.get("job_id", Json::Value()).asString() != original["job_id"].asString() ||
                    response.get("selected_node", Json::Value()).asString() != original["selected_node"].asString() ||
                    response.get("target_language", Json::Value()).asString() != original["target_language"].asString() ||
                    !response.isMember("code") || !response["code"].isString() || response["code"].asString().empty()) {
                    throw TransportUnresolved("invalid translation result");
                }
                
                (*entry_ptr)["response"] = response;
                (*entry_ptr)["status"] = "completed";
                save(state);
                release_attempt(original, *entry_ptr);
                return response;
            }

            if (state_str == "failed" || state_str == "unknown") {
                (*entry_ptr)["status"] = state_str;
                save(state);
                if (state_str == "failed") {
                    release_attempt(original, *entry_ptr);
                }
                throw TransportUnresolved("attempt requires reconciliation");
            }

            if (state_str != "running" || clock() >= deadline) {
                throw TransportUnresolved("attempt is unresolved");
            }

            sleep_func(interval);
            status = Json::Value(Json::nullValue);
        }
    }
};
