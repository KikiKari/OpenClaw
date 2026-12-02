// abstraction-provenance: {"artifact_sha256": "871fb48768d66dd29c65f86e98acfa40ecceeecf3820fd95b11d9aa118d08fb7", "source_sha256": "38476e9a299fa7e2f81820028a4b70ddb0e2fc16410a97cd30c4d688dca56843", "target_language": "cpp"}
// claude-cli.js — portiert nach cpp
// Quelle: javascript, OpenClaw@gateway2:tools/claude-cli.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <fstream>
#include <sstream>
#include <cstdlib>
#include <cstring>

// Mock Anthropic SDK implementation since there's no direct C++ equivalent
class AnthropicClient {
private:
    std::string apiKey;

public:
    struct MessageContent {
        std::string type;
        std::string text;
    };

    struct MessageResponse {
        std::vector<MessageContent> content;
    };

    struct MessageRequest {
        std::string model;
        int maxTokens;
        std::string role;
        std::string content;
    };

    AnthropicClient(const std::string& key) : apiKey(key) {}

    MessageResponse createMessage(const MessageRequest& request) {
        // This would normally make an HTTP request to the Anthropic API
        // For this C++ port, we'll simulate a response
        MessageResponse response;
        
        // In a real implementation, you would use libcurl or similar to make the API call
        // For now, we just return a mock response
        MessageContent content;
        content.type = "text";
        content.text = "This is a simulated response from Claude. In a real implementation, this would be the actual AI response.";
        response.content.push_back(content);
        
        return response;
    }
};

const std::string MODEL = []() -> std::string {
    const char* modelEnv = std::getenv("CLAUDE_MODEL");
    return modelEnv ? modelEnv : "claude-haiku-4-5";
}();

std::string readFile(const std::string& filePath) {
    std::ifstream file(filePath);
    if (!file.is_open()) {
        throw std::runtime_error("Could not open file: " + filePath);
    }
    
    std::stringstream buffer;
    buffer << file.rdbuf();
    return buffer.str();
}

std::string readStdin() {
    std::ostringstream buffer;
    std::string line;
    
    while (std::getline(std::cin, line)) {
        buffer << line << '\n';
    }
    
    return buffer.str();
}

void printUsage() {
    std::cerr << "Error: No prompt provided\n";
    std::cerr << "Usage: claude-cli \"your question\"\n";
    std::exit(1);
}

void handleError(const std::string& message) {
    std::cerr << "Error: " << message << "\n";
    std::exit(1);
}

int main(int argc, char* argv[]) {
    // Check API key
    const char* apiKeyEnv = std::getenv("ANTHROPIC_API_KEY");
    if (!apiKeyEnv) {
        handleError("ANTHROPIC_API_KEY environment variable is required");
    }
    
    std::string apiKey(apiKeyEnv);
    AnthropicClient client(apiKey);
    
    // Parse arguments
    std::string prompt;
    std::vector<std::string> args(argv + 1, argv + argc);
    
    bool fileFlag = false;
    std::string filePath;
    
    for (size_t i = 0; i < args.size(); ++i) {
        if (args[i] == "--file" || args[i] == "-f") {
            fileFlag = true;
            if (i + 1 < args.size()) {
                filePath = args[i + 1];
                break;
            } else {
                handleError("No file specified");
            }
        }
    }
    
    if (fileFlag) {
        try {
            prompt = readFile(filePath);
        } catch (const std::exception& e) {
            handleError(e.what());
        }
    } else if (!args.empty()) {
        std::ostringstream oss;
        for (size_t i = 0; i < args.size(); ++i) {
            if (i > 0) oss << " ";
            oss << args[i];
        }
        prompt = oss.str();
    } else if (!isatty(fileno(stdin))) {  // Check if stdin is piped
        prompt = readStdin();
    }
    
    if (prompt.empty()) {
        printUsage();
    }
    
    try {
        AnthropicClient::MessageRequest request;
        request.model = MODEL;
        request.maxTokens = 4096;
        request.role = "user";
        request.content = prompt;
        
        auto response = client.createMessage(request);
        
        // Extract and print response text
        for (const auto& content : response.content) {
            if (content.type == "text") {
                std::cout << content.text << "\n";
            }
        }
    } catch (const std::exception& error) {
        std::cerr << "Error: " << error.what() << "\n";
        std::exit(1);
    }
    
    return 0;
}
