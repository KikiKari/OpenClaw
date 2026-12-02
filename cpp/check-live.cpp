// abstraction-provenance: {"artifact_sha256": "be727e6308c6687d2b0009f42eddd72333f3ce9ad7b76198bdb32b998097ff15", "source_sha256": "c359490b2e3dc4b36d5ecbf94f7303d0eb3cb5cf5531b040dbb34c26499aa85d", "target_language": "cpp"}
// check-live.js — portiert nach cpp
// Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-live.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <curl/curl.h>
#include <json/json.h>
#include <cstdlib>

// Callback function to write response data
static size_t WriteCallback(void* contents, size_t size, size_t nmemb, std::string* response) {
    size_t totalSize = size * nmemb;
    response->append((char*)contents, totalSize);
    return totalSize;
}

std::string getUsername(int argc, char* argv[]) {
    if (argc > 1) {
        std::string username = argv[1];
        // Remove leading @ symbols
        size_t start = username.find_first_not_of('@');
        if (start != std::string::npos) {
            return username.substr(start);
        }
    }
    return "example_creator";
}

int main(int argc, char* argv[]) {
    std::string username = getUsername(argc, argv);
    
    CURL* curl;
    CURLcode res;
    
    curl = curl_easy_init();
    if (!curl) {
        std::cerr << "Fehler beim Initialisieren von cURL" << std::endl;
        return 1;
    }
    
    std::string url = "https://www.tiktok.com/@@" + username + "/live";
    
    std::string response;
    curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, &response);
    curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
    curl_easy_setopt(curl, CURLOPT_USERAGENT, "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36");
    
    res = curl_easy_perform(curl);
    
    if (res != CURLE_OK) {
        std::cerr << "Fehler beim Prüfen des Status: " << curl_easy_strerror(res) << std::endl;
        curl_easy_cleanup(curl);
        return 1;
    }
    
    long response_code;
    curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &response_code);
    
    // Simple heuristic: if we get a redirect or 200 with room info, likely live
    // Note: This is a simplified approach as TikTok's live detection requires more complex logic
    if (response_code == 200 && response.find("room_id") != std::string::npos) {
        std::cout << "✅ @" << username << " IST LIVE!" << std::endl;
        std::cout << "Hinweis: Stream-ID und Zuschauerzahl benötigen komplexere API-Abfragen" << std::endl;
    } else {
        std::cout << "❌ @" << username << " ist NICHT live." << std::endl;
    }
    
    curl_easy_cleanup(curl);
    return 0;
}
