// abstraction-provenance: {"artifact_sha256": "f59f64fd7265407d8c8e50df3330ff3898f583401b381b0ca175f323386d3d18", "source_sha256": "f7457ec6452a4969ad6708091f75664b03dee50579a9e0760734e91cbf81285d", "target_language": "cpp"}
// client.py — portiert nach cpp
// Quelle: python, OpenClaw@main:openclaw/client.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <string>
#include <map>
#include <memory>
#include <stdexcept>
#include <curl/curl.h>
#include <nlohmann/json.hpp>

using json = nlohmann::json;

// Callback function to write response data into a string
size_t WriteCallback(void* contents, size_t size, size_t nmemb, std::string* userp) {
    size_t total_size = size * nmemb;
    userp->append((char*)contents, total_size);
    return total_size;
}

class GatewayClient {
private:
    std::string url;
    long timeout;

public:
    /** HTTP client for a single OpenClaw gateway node. */
    GatewayClient(const std::string& url, long timeout = 5) : url(url), timeout(timeout) {
        // Remove trailing slash if present
        if (!this->url.empty() && this->url.back() == '/') {
            this->url.pop_back();
        }
    }

    /** Perform GET request to /health endpoint */
    json health() {
        CURL* curl = curl_easy_init();
        if (!curl) {
            throw std::runtime_error("Failed to initialize CURL");
        }

        std::string readBuffer;
        curl_easy_setopt(curl, CURLOPT_URL, (url + "/health").c_str());
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, timeout);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &readBuffer);

        CURLcode res = curl_easy_perform(curl);
        if (res != CURLE_OK) {
            curl_easy_cleanup(curl);
            throw std::runtime_error("CURL request failed: " + std::string(curl_easy_strerror(res)));
        }

        curl_easy_cleanup(curl);
        return json::parse(readBuffer);
    }

    /** Send POST request with JSON payload */
    json send(const json& payload, const std::string& endpoint = "/api/agent") {
        CURL* curl = curl_easy_init();
        if (!curl) {
            throw std::runtime_error("Failed to initialize CURL");
        }

        std::string readBuffer;
        std::string json_data = payload.dump();

        struct curl_slist* headers = nullptr;
        headers = curl_slist_append(headers, "Content-Type: application/json");

        curl_easy_setopt(curl, CURLOPT_URL, (url + endpoint).c_str());
        curl_easy_setopt(curl, CURLOPT_POSTFIELDS, json_data.c_str());
        curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, timeout);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &readBuffer);

        CURLcode res = curl_easy_perform(curl);
        if (res != CURLE_OK) {
            curl_slist_free_all(headers);
            curl_easy_cleanup(curl);
            throw std::runtime_error("CURL request failed: " + std::string(curl_easy_strerror(res)));
        }

        curl_slist_free_all(headers);
        curl_easy_cleanup(curl);
        return json::parse(readBuffer);
    }
};
