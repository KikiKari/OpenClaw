// abstraction-provenance: {"artifact_sha256": "959271f74fe3923eb25ecde40484fad6a0e94dc6f1cb0631d5cf7bb3288a6ff2", "source_sha256": "9411ee01f75190a7b3bf9f276fc6bb624d2c943629885c1ddfc9f71a0039070e", "target_language": "cpp"}
// gemini-ask.js — portiert nach cpp
// Quelle: javascript, OpenClaw@gateway1:scripts/gemini-ask.js
// auch in: OpenClaw@gateway2:scripts/gemini-ask.js
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <fstream>
#include <sstream>
#include <cstdlib>
#include <cstring>
#include <algorithm>
#include <curl/curl.h>
#include <json/json.h>

/**
 * gemini-ask.cpp - CLI tool for Google Gemini API
 * 
 * Usage:
 *   ./gemini-ask "Your question here"
 *   echo "Your question" | ./gemini-ask
 *   ./gemini-ask --file prompt.txt
 *   ./gemini-ask --model gemini-pro "Your question"
 * 
 * Environment:
 *   GEMINI_API_KEY - Required API key
 *   GEMINI_MODEL   - Optional default model (default: gemini-pro)
 */

// Callback function to write CURL response to string
size_t WriteCallback(void* contents, size_t size, size_t nmemb, std::string* response) {
    size_t totalSize = size * nmemb;
    response->append((char*)contents, totalSize);
    return totalSize;
}

std::string DEFAULT_MODEL;

// Function to trim whitespace from both ends of a string
std::string trim(const std::string& str) {
    const std::string whitespace = " \t\n\r\f\v";
    size_t start = str.find_first_not_of(whitespace);
    if (start == std::string::npos) return "";
    size_t end = str.find_last_not_of(whitespace);
    return str.substr(start, end - start + 1);
}

// Function to read file content
std::string readFile(const std::string& filePath) {
    std::ifstream file(filePath);
    if (!file.is_open()) {
        std::cerr << "Error: Could not open file " << filePath << std::endl;
        exit(1);
    }
    std::stringstream buffer;
    buffer << file.rdbuf();
    return buffer.str();
}

// Function to read from stdin
std::string readStdin() {
    std::stringstream buffer;
    buffer << std::cin.rdbuf();
    return buffer.str();
}

// Function to make API call to Gemini
std::string callGeminiAPI(const std::string& apiKey, const std::string& model, 
                         const std::string& prompt, const std::string& systemPrompt) {
    CURL* curl;
    CURLcode res;
    std::string response_string;
    
    curl = curl_easy_init();
    if (!curl) {
        std::cerr << "Error: Failed to initialize CURL" << std::endl;
        exit(1);
    }
    
    std::string url = "https://generativelanguage.googleapis.com/v1beta/models/" + model + ":generateContent?key=" + apiKey;
    
    Json::Value jsonBody;
    if (!systemPrompt.empty()) {
        Json::Value history(Json::arrayValue);
        Json::Value userEntry;
        userEntry["role"] = "user";
        userEntry["parts"][0]["text"] = systemPrompt;
        history.append(userEntry);
        
        Json::Value modelEntry;
        modelEntry["role"] = "model";
        modelEntry["parts"][0]["text"] = "Understood. I will follow that instruction.";
        history.append(modelEntry);
        
        jsonBody["contents"][0]["role"] = "user";
        jsonBody["contents"][0]["parts"][0]["text"] = prompt;
        jsonBody["history"] = history;
    } else {
        jsonBody["contents"][0]["role"] = "user";
        jsonBody["contents"][0]["parts"][0]["text"] = prompt;
    }
    
    jsonBody["generationConfig"]["maxOutputTokens"] = 8192;
    jsonBody["generationConfig"]["temperature"] = 0.7;
    jsonBody["generationConfig"]["topP"] = 0.95;
    
    Json::StreamWriterBuilder builder;
    builder["indentation"] = ""; // Compact output
    std::string requestBody = Json::writeString(builder, jsonBody);
    
    struct curl_slist* headers = NULL;
    headers = curl_slist_append(headers, "Content-Type: application/json");
    
    curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
    curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
    curl_easy_setopt(curl, CURLOPT_POSTFIELDS, requestBody.c_str());
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, &response_string);
    curl_easy_setopt(curl, CURLOPT_USERAGENT, "gemini-ask-cpp/1.0");
    
    res = curl_easy_perform(curl);
    
    if (res != CURLE_OK) {
        std::cerr << "Error: CURL request failed: " << curl_easy_strerror(res) << std::endl;
        curl_easy_cleanup(curl);
        curl_slist_free_all(headers);
        exit(1);
    }
    
    long response_code;
    curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &response_code);
    
    curl_easy_cleanup(curl);
    curl_slist_free_all(headers);
    
    if (response_code != 200) {
        std::cerr << "Error: API request failed with status code " << response_code << std::endl;
        std::cerr << "Response: " << response_string << std::endl;
        exit(1);
    }
    
    return response_string;
}

// Function to extract text from JSON response
std::string extractTextFromResponse(const std::string& jsonResponse) {
    Json::CharReaderBuilder readerBuilder;
    Json::Value root;
    std::unique_ptr<Json::CharReader> reader(readerBuilder.newCharReader());
    
    std::string errors;
    bool parsingSuccessful = reader->parse(jsonResponse.c_str(), 
                                          jsonResponse.c_str() + jsonResponse.size(), 
                                          &root, &errors);
    
    if (!parsingSuccessful) {
        std::cerr << "Error: Failed to parse JSON response" << std::endl;
        std::cerr << errors << std::endl;
        exit(1);
    }
    
    if (root.isMember("candidates") && root["candidates"].isArray() && 
        root["candidates"].size() > 0) {
        const Json::Value& candidate = root["candidates"][0];
        if (candidate.isMember("content") && candidate["content"].isMember("parts")) {
            const Json::Value& parts = candidate["content"]["parts"];
            if (parts.isArray() && parts.size() > 0) {
                return parts[0]["text"].asString();
            }
        }
    }
    
    return "";
}

int main(int argc, char* argv[]) {
    // Initialize DEFAULT_MODEL from environment
    const char* modelEnv = std::getenv("GEMINI_MODEL");
    DEFAULT_MODEL = modelEnv ? modelEnv : "gemini-pro";
    
    // Check API key
    const char* apiKeyEnv = std::getenv("GEMINI_API_KEY");
    if (!apiKeyEnv) {
        std::cerr << "Error: GEMINI_API_KEY environment variable is required" << std::endl;
        return 1;
    }
    std::string apiKey(apiKeyEnv);
    
    // Parse arguments
    std::string prompt = "";
    std::string modelName = DEFAULT_MODEL;
    std::string systemPrompt = "";
    std::vector<std::string> args(argv + 1, argv + argc);
    
    // Check for --model flag
    auto modelIt = std::find_if(args.begin(), args.end(), 
                               [](const std::string& s) { 
                                   return s == "--model" || s == "-m"; 
                               });
    if (modelIt != args.end()) {
        auto index = std::distance(args.begin(), modelIt);
        if (index + 1 < static_cast<long>(args.size())) {
            modelName = args[index + 1];
            args.erase(modelIt, modelIt + 2);
        }
    }
    
    // Check for --system flag
    auto systemIt = std::find_if(args.begin(), args.end(),
                                [](const std::string& s) {
                                    return s == "--system" || s == "-s";
                                });
    if (systemIt != args.end()) {
        auto index = std::distance(args.begin(), systemIt);
        if (index + 1 < static_cast<long>(args.size())) {
            systemPrompt = args[index + 1];
            args.erase(systemIt, systemIt + 2);
        }
    }
    
    // Check for --file flag
    auto fileIt = std::find_if(args.begin(), args.end(),
                              [](const std::string& s) {
                                  return s == "--file" || s == "-f";
                              });
    if (fileIt != args.end()) {
        auto index = std::distance(args.begin(), fileIt);
        if (index + 1 >= static_cast<long>(args.size())) {
            std::cerr << "Error: No file specified" << std::endl;
            return 1;
        }
        std::string filePath = args[index + 1];
        prompt = readFile(filePath);
        args.erase(fileIt, fileIt + 2);
    } else if (!args.empty()) {
        std::ostringstream oss;
        for (size_t i = 0; i < args.size(); ++i) {
            if (i > 0) oss << " ";
            oss << args[i];
        }
        prompt = oss.str();
    } else if (!isatty(fileno(stdin))) {
        prompt = readStdin();
    }
    
    if (trim(prompt).empty()) {
        std::cerr << "Error: No prompt provided" << std::endl;
        std::cerr << "Usage: gemini-ask \"your question\"" << std::endl;
        std::cerr << "       gemini-ask --model gemini-pro \"your question\"" << std::endl;
        std::cerr << "       echo \"your question\" | gemini-ask" << std::endl;
        return 1;
    }
    
    try {
        std::string jsonResponse = callGeminiAPI(apiKey, modelName, prompt, systemPrompt);
        std::string text = extractTextFromResponse(jsonResponse);
        std::cout << text << std::endl;
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        if (std::string(e.what()).find("API key") != std::string::npos) {
            std::cerr << "Make sure GEMINI_API_KEY is set correctly" << std::endl;
        }
        return 1;
    }
    
    return 0;
}
