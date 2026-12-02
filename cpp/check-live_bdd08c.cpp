// abstraction-provenance: {"artifact_sha256": "b40591aa4775026a970e4304e2910847ce8c2077d72d6d31143d333d6c8b1bb7", "source_sha256": "bdd08cb7cb317990edf3c4e23730ea74210ea701ec4672659edbcc854c321666", "target_language": "cpp"}
// check-live.js — portiert nach cpp
// Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-live.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <cstdlib>
#include <ctime>
#include <curl/curl.h>
#include <json/json.h>

// LEGACY PROTOTYPE: retained for history only.
// Use tiktok-monitor/tiktok_dispatch.py for operational checks.

struct RoomInfo {
    bool isLive;
    std::string roomId;
    int viewerCount;
};

class WebcastPushConnection {
private:
    std::string username;
    
    static size_t WriteCallback(void* contents, size_t size, size_t nmemb, std::string* userp) {
        userp->append((char*)contents, size * nmemb);
        return size * nmemb;
    }
    
public:
    WebcastPushConnection(const std::string& user) : username(user) {}
    
    RoomInfo getRoomInfo() {
        CURL* curl;
        CURLcode res;
        std::string readBuffer;
        RoomInfo info;
        
        curl = curl_easy_init();
        if(curl) {
            std::string url = "https://www.tiktok.com/@";
            url += username;
            url += "/live";
            
            curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
            curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
            curl_easy_setopt(curl, CURLOPT_WRITEDATA, &readBuffer);
            curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
            curl_easy_setopt(curl, CURLOPT_USERAGENT, "Mozilla/5.0");
            curl_easy_setopt(curl, CURLOPT_TIMEOUT, 30L);
            
            res = curl_easy_perform(curl);
            curl_easy_cleanup(curl);
            
            // Simple parsing - in reality you'd need to parse the HTML/JSON properly
            // This is a simplified version for demonstration
            info.isLive = (readBuffer.find("live") != std::string::npos && 
                          readBuffer.find("roomId") != std::string::npos);
            info.roomId = "unknown"; // Would extract from response
            info.viewerCount = 0;    // Would extract from response
            
            // More sophisticated parsing would be needed here
        }
        
        return info;
    }
};

std::string getCurrentTime() {
    time_t now = time(0);
    struct tm tstruct;
    char buf[80];
    tstruct = *localtime(&now);
    strftime(buf, sizeof(buf), "%d.%m.%Y %H:%M:%S", &tstruct);
    return std::string(buf);
}

int main(int argc, char* argv[]) {
    std::string username = "example_creator";
    if (argc > 1) {
        username = argv[1];
    }
    
    WebcastPushConnection connection(username);
    
    try {
        RoomInfo state = connection.getRoomInfo();
        
        if (state.isLive) {
            std::cout << "✅ @" << username << " IST LIVE!" << std::endl;
            std::cout << "Stream ID: " << state.roomId << std::endl;
            std::cout << "Zuschauer: " << (state.viewerCount > 0 ? std::to_string(state.viewerCount) : "unbekannt") << std::endl;
            std::cout << "Startzeit: " << getCurrentTime() << std::endl;
            return 0;
        } else {
            std::cout << "❌ @" << username << " ist NICHT live." << std::endl;
            return 0;
        }
    } catch (const std::exception& error) {
        std::cerr << "Fehler beim Prüfen des Status: " << error.what() << std::endl;
        return 1;
    }
}
