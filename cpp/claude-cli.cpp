// abstraction-provenance: {"artifact_sha256": "fe5621c337bd50c5c8dfd3d9470aa7110e3d5ff2896fda83e4dd561c4683ed34", "source_sha256": "a14498ce13cd2173723c59f53c62b8fee2daa9a666a53d60c43897e117dd9cf8", "target_language": "cpp"}
// claude-cli.js — portiert nach cpp
// Quelle: javascript, OpenClaw@gateway1:network/claude-cli.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <fstream>
#include <sstream>
#include <cstdlib>
#include <cstring>
#include <curl/curl.h>
#include <unistd.h>
#include <nlohmann/json.hpp>

using json = nlohmann::json;

// Callback function to write CURL response to string
size_t WriteCallback(void* contents, size_t size, size_t nmemb, std::string* response) {
    size_t total_size = size * nmemb;
    response->append((char*)contents, total_size);
    return total_size;
}

std::string MODEL = "claude-fable-5";

int main(int argc, char* argv[]) {
    // Initialize CURL globally
    curl_global_init(CURL_GLOBAL_ALL);
    
    // Check API key
    const char* api_key_env = std::getenv("ANTHROPIC_API_KEY");
    if (!api_key_env) {
        std::cerr << "Error: ANTHROPIC_API_KEY environment variable is required" << std::endl;
        return 1;
    }
    std::string api_key(api_key_env);
    
    // Check for model override
    const char* model_env = std::getenv("CLAUDE_MODEL");
    if (model_env) {
        MODEL = std::string(model_env);
    }
    
    // Parse arguments
    std::string prompt = "";
    
    // Check for --file or -f flag
    bool file_flag = false;
    std::string file_path = "";
    
    for (int i = 1; i < argc; i++) {
        if (std::strcmp(argv[i], "--file") == 0 || std::strcmp(argv[i], "-f") == 0) {
            file_flag = true;
            if (i + 1 < argc) {
                file_path = argv[i + 1];
            } else {
                std::cerr << "Error: No file specified" << std::endl;
                return 1;
            }
            break;
        }
    }
    
    if (file_flag) {
        if (file_path.empty()) {
            std::cerr << "Error: No file specified" << std::endl;
            return 1;
        }
        
        std::ifstream file(file_path);
        if (!file.is_open()) {
            std::cerr << "Error: Could not open file " << file_path << std::endl;
            return 1;
        }
        
        std::stringstream buffer;
        buffer << file.rdbuf();
        prompt = buffer.str();
        file.close();
    } else if (argc > 1) {
        // Join all arguments with spaces
        for (int i = 1; i < argc; i++) {
            if (i > 1) prompt += " ";
            prompt += argv[i];
        }
    } else if (!isatty(STDIN_FILENO)) {
        // Read from stdin
        std::ostringstream buffer;
        std::string line;
        while (std::getline(std::cin, line)) {
            buffer << line << "\n";
        }
        prompt = buffer.str();
    }
    
    if (prompt.empty() || prompt.find_first_not_of(" \t\n\r\f\v") == std::string::npos) {
        std::cerr << "Error: No prompt provided" << std::endl;
        std::cerr << "Usage: claude-cli \"your question\"" << std::endl;
        return 1;
    }
    
    try {
        // Create JSON payload
        json messages_json = {
            {"role", "user"},
            {"content", prompt}
        };
        
        json request_body = {
            {"model", MODEL},
            {"max_tokens", 4096},
            {"messages", json::array({messages_json})}
        };
        
        // Prepare CURL
        CURL* curl = curl_easy_init();
        if (!curl) {
            std::cerr << "Error: Failed to initialize CURL" << std::endl;
            return 1;
        }
        
        std::string response_string;
        std::string header_string;
        
        // Set CURL options
        curl_easy_setopt(curl, CURLOPT_URL, "https://api.anthropic.com/v1/messages");
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &response_string);
        curl_easy_setopt(curl, CURLOPT_HEADERDATA, &header_string);
        
        // Set headers
        struct curl_slist* headers = nullptr;
        headers = curl_slist_append(headers, ("x-api-key: " + api_key).c_str());
        headers = curl_slist_append(headers, "Content-Type: application/json");
        headers = curl_slist_append(headers, "anthropic-version: 2023-06-01");
        curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
        
        // Set POST data
        std::string json_str = request_body.dump();
        curl_easy_setopt(curl, CURLOPT_POSTFIELDS, json_str.c_str());
        
        // Perform the request
        CURLcode res = curl_easy_perform(curl);
        
        if (res != CURLE_OK) {
            std::cerr << "Error: CURL request failed: " << curl_easy_strerror(res) << std::endl;
            curl_slist_free_all(headers);
            curl_easy_cleanup(curl);
            return 1;
        }
        
        // Clean up
        curl_slist_free_all(headers);
        curl_easy_cleanup(curl);
        
        // Parse response
        json response_json = json::parse(response_string);
        
        // Extract and print response text
        if (response_json.contains("content")) {
            for (const auto& content : response_json["content"]) {
                if (content["type"] == "text") {
                    std::cout << content["text"] << std::endl;
                }
            }
        }
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }
    
    curl_global_cleanup();
    return 0;
}
