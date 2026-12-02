// abstraction-provenance: {"artifact_sha256": "62211f183a8d2be695e361d9aee611c90c4961bfe3559444ef3801551a807ada", "source_sha256": "aba9e4133d8c25ec468afdd7084ad0ebd41e058279a5f476f96412f6ab86f87f", "target_language": "cpp"}
// check-now.js — portiert nach cpp
// Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-now.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <cstdlib>
#include <curl/curl.h>
#include <json/json.h>

// Callback function to write response data into a string
static size_t WriteCallback(void* contents, size_t size, size_t nmemb, std::string* response) {
    size_t totalSize = size * nmemb;
    response->append((char*)contents, totalSize);
    return totalSize;
}

// Function to make HTTP GET request
std::string httpGet(const std::string& url) {
    CURL* curl;
    CURLcode res;
    std::string response;

    curl = curl_easy_init();
    if(curl) {
        curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &response);
        curl_easy_setopt(curl, CURLOPT_USERAGENT, "check-now-cpp/1.0");
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        
        res = curl_easy_perform(curl);
        curl_easy_cleanup(curl);
    }
    
    return response;
}

// @deprecated Legacy API probe. Not a canonical Live-status signal.
// See /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md.

int main(int argc, char* argv[]) {
    // Get username from command line arguments or use default
    std::string username = "example_creator";
    if (argc > 1) {
        username = argv[1];
        // Remove leading @ characters if present
        size_t start_pos = username.find_first_not_of('@');
        if (start_pos != std::string::npos) {
            username = username.substr(start_pos);
        }
    }

    try {
        // Construct the TikTok API URL
        std::string url = "https://www.tiktok.com/api/live/detail/?aid=1988&roomID=" + username;
        
        // Make HTTP request
        std::string response = httpGet(url);
        
        // Parse JSON response
        Json::Value root;
        Json::Reader reader;
        bool parsingSuccessful = reader.parse(response, root);
        
        if (!parsingSuccessful) {
            std::cout << "ERROR: Failed to parse JSON" << std::endl;
            return 0;
        }
        
        // Check if live stream data exists
        if (root.isMember("LiveRoomInfo")) {
            const Json::Value& liveRoomInfo = root["LiveRoomInfo"];
            
            if (liveRoomInfo.isMember("status") && liveRoomInfo["status"] == 2) { // 2 means live
                if (liveRoomInfo.isMember("streamData")) {
                    const Json::Value& streamData = liveRoomInfo["streamData"];
                    
                    std::string flv_url = "NOT_FOUND";
                    std::string hls_url = "NOT_FOUND";
                    std::string rtmp_url = "NOT_FOUND";
                    
                    if (streamData.isMember("pull_data")) {
                        const Json::Value& pullData = streamData["pull_data"];
                        
                        if (pullData.isMember("stream_data")) {
                            const Json::Value& streamUrls = pullData["stream_data"];
                            
                            if (streamUrls.isMember("flv_url")) {
                                flv_url = streamUrls["flv_url"].asString();
                            }
                            
                            if (streamUrls.isMember("hls_url")) {
                                hls_url = streamUrls["hls_url"].asString();
                            }
                            
                            if (streamUrls.isMember("rtmp_url")) {
                                rtmp_url = streamUrls["rtmp_url"].asString();
                            }
                        }
                    }
                    
                    std::cout << "FLV_URL: " << flv_url << std::endl;
                    std::cout << "HLS_URL: " << hls_url << std::endl;
                    std::cout << "RTMP_URL: " << rtmp_url << std::endl;
                } else {
                    std::cout << "OFFLINE" << std::endl;
                }
            } else {
                std::cout << "OFFLINE" << std::endl;
            }
        } else {
            std::cout << "OFFLINE" << std::endl;
        }
    } catch (const std::exception& e) {
        std::cout << "ERROR: " << e.what() << std::endl;
    }
    
    return 0;
}
