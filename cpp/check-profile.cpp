// abstraction-provenance: {"artifact_sha256": "59007d21aaf5bbbe7de21820c7c2a0885f4cfd1f0852c96690a19f984302b434", "source_sha256": "88a5f9a4aff0e1b8e6e4e360625cee96c265ef41648fe27846945d2aea686943", "target_language": "cpp"}
// check-profile.js — portiert nach cpp
// Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-profile.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <chrono>
#include <thread>
#include <nlohmann/json.hpp>
#include <curl/curl.h>
#include <regex>

// Simulate a basic headless browser using libcurl and custom parsing logic
// This is a simplified version that mimics the JavaScript behavior

using json = nlohmann::json;

// Callback function to write received data into a string
size_t WriteCallback(void* contents, size_t size, size_t nmemb, std::string* userp) {
    size_t totalSize = size * nmemb;
    userp->append((char*)contents, totalSize);
    return totalSize;
}

std::string fetchPage(const std::string& url) {
    CURL* curl;
    CURLcode res;
    std::string readBuffer;

    curl = curl_easy_init();
    if(curl) {
        curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &readBuffer);
        curl_easy_setopt(curl, CURLOPT_USERAGENT, "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36");
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, 30L); // 30 seconds timeout
        res = curl_easy_perform(curl);
        curl_easy_cleanup(curl);
    }
    return readBuffer;
}

bool containsSubstring(const std::string& haystack, const std::string& needle) {
    return haystack.find(needle) != std::string::npos;
}

bool regexMatch(const std::string& text, const std::string& pattern) {
    std::regex re(pattern, std::regex_constants::icase);
    return std::regex_search(text, re);
}

int main(int argc, char* argv[]) {
    if (argc < 2) {
        std::cerr << "Usage: ./check-profile <username>" << std::endl;
        return 1;
    }

    std::string username = argv[1];
    std::string url = "https://www.tiktok.com/@" + username;

    try {
        // Fetch page content
        std::string htmlContent = fetchPage(url);

        // Simulate waiting for page load
        std::this_thread::sleep_for(std::chrono::seconds(2));

        // Check 1: data-e2e="live-icon"
        bool liveIcon = containsSubstring(htmlContent, "data-e2e=\"live-icon\"");

        // Check 2: LIVE Badge (exact text match)
        bool liveBadgeVisible = regexMatch(htmlContent, R"(\bLIVE\b)");

        // Check 3: Red border around profile image (simplified simulation)
        bool hasLiveBorder = false;
        std::vector<std::string> profileSelectors = {
            "img[data-e2e=\"avatar\"]",
            "div[data-e2e=\"profile-avatar\"] img",
            "[class*=\"avatar\"] img"
        };

        // Simplified check for red indicators in CSS styles
        std::vector<std::string> redIndicators = {"255", "fe2c55", "#fe2c"};
        for (const auto& indicator : redIndicators) {
            if (containsSubstring(htmlContent, indicator)) {
                hasLiveBorder = true;
                break;
            }
        }

        // Check 4: Live link
        bool hasLiveLink = containsSubstring(htmlContent, "href=\"/live\"") || containsSubstring(htmlContent, "href=\".*\\/live\"");

        // Check 5: Live indicator class
        bool liveIndicator = containsSubstring(htmlContent, "live-indicator") || containsSubstring(htmlContent, "LiveBadge");

        // Determine if user is live
        bool isLive = liveIcon || liveBadgeVisible || hasLiveBorder || hasLiveLink || liveIndicator;

        // Create JSON response
        json result = {
            {"username", username},
            {"isLive", isLive},
            {"url", url},
            {"timestamp", std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::system_clock::now().time_since_epoch()).count()},
            {"indicators", {
                {"liveIcon", liveIcon},
                {"liveBadge", liveBadgeVisible},
                {"liveBorder", hasLiveBorder},
                {"liveLink", hasLiveLink},
                {"liveIndicator", liveIndicator}
            }}
        };

        std::cout << result.dump(2) << std::endl;
        return isLive ? 0 : 1;

    } catch (const std::exception& e) {
        json errorResult = {
            {"error", true},
            {"message", e.what()}
        };
        std::cerr << errorResult.dump(2) << std::endl;
        return 1;
    }
}
