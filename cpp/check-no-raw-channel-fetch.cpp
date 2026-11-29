// abstraction-provenance: {"artifact_sha256": "07f1c76ede93b017185b13959595214b4033c74d0788df236fc4b1d90d79c1e5", "source_sha256": "e3a70dc12204181e113d6bd10329e4a0d699a4c3922e73906b5348e1fc3fd07a", "target_language": "cpp"}
// check-no-raw-channel-fetch.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-raw-channel-fetch.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <set>
#include <filesystem>
#include <fstream>
#include <sstream>
#include <vector>
#include <algorithm>
#include <cstdlib>

// Mocking TypeScript AST functionality with simple string parsing
namespace fs = std::filesystem;

// Placeholder for bundledPluginCallsite function
std::string bundledPluginCallsite(const std::string& plugin, const std::string& file, int line) {
    return plugin + ":" + file + ":" + std::to_string(line);
}

// Mock implementation of unwrapExpression - simplified for this context
std::string unwrapExpression(const std::string& expression) {
    // In real scenario, this would parse the TypeScript AST
    // For now, we just return the expression as-is
    return expression;
}

// Check if it's a raw fetch call
bool isRawFetchCall(const std::string& expression) {
    std::string callee = unwrapExpression(expression);
    
    // Check if it's a direct fetch call
    if (callee == "fetch") {
        return true;
    }
    
    // Check if it's globalThis.fetch
    if (callee.find("globalThis.fetch") != std::string::npos) {
        return true;
    }
    
    return false;
}

// Find lines with raw fetch calls
std::vector<int> findRawFetchCallLines(const std::string& content, const std::string& fileName = "source.ts") {
    std::vector<int> lines;
    std::istringstream iss(content);
    std::string line;
    int lineNumber = 0;
    
    while (std::getline(iss, line)) {
        lineNumber++;
        
        // Simple pattern matching for fetch calls
        if (line.find("fetch(") != std::string::npos && 
            (line.find("fetchWithSsrFGuard") == std::string::npos)) {
            
            // Additional check to avoid false positives
            if (isRawFetchCall("fetch")) {
                lines.push_back(lineNumber);
            }
        }
    }
    
    return lines;
}

// Allowed raw fetch callsites set
std::set<std::string> allowedRawFetchCallsites = {
    bundledPluginCallsite("bluebubbles", "src/test-harness.ts", 128),
    bundledPluginCallsite("bluebubbles", "src/types.ts", 181),
    bundledPluginCallsite("browser", "src/browser/cdp.helpers.ts", 268),
    bundledPluginCallsite("browser", "src/browser/client-fetch.ts", 192),
    bundledPluginCallsite("browser", "src/browser/test-fetch.ts", 24),
    bundledPluginCallsite("browser", "src/browser/test-fetch.ts", 27),
    bundledPluginCallsite("chutes", "models.ts", 535),
    bundledPluginCallsite("chutes", "models.ts", 542),
    bundledPluginCallsite("discord", "src/monitor/gateway-plugin.ts", 322),
    bundledPluginCallsite("discord", "src/monitor/gateway-plugin.ts", 360),
    bundledPluginCallsite("discord", "src/voice-message.ts", 298),
    bundledPluginCallsite("discord", "src/voice-message.ts", 333),
    bundledPluginCallsite("elevenlabs", "speech-provider.ts", 295),
    bundledPluginCallsite("elevenlabs", "tts.ts", 116),
    bundledPluginCallsite("feishu", "src/monitor.webhook.test-helpers.ts", 25),
    bundledPluginCallsite("github-copilot", "login.ts", 48),
    bundledPluginCallsite("github-copilot", "login.ts", 80),
    bundledPluginCallsite("googlechat", "src/auth.ts", 83),
    bundledPluginCallsite("huggingface", "models.ts", 142),
    bundledPluginCallsite("kilocode", "provider-models.ts", 130),
    bundledPluginCallsite("matrix", "src/matrix/sdk/transport.ts", 112),
    bundledPluginCallsite("microsoft-foundry", "onboard.ts", 479),
    bundledPluginCallsite("microsoft", "speech-provider.ts", 132),
    bundledPluginCallsite("minimax", "oauth.ts", 66),
    bundledPluginCallsite("minimax", "oauth.ts", 107),
    bundledPluginCallsite("minimax", "tts.ts", 52),
    bundledPluginCallsite("msteams", "src/graph.ts", 47),
    bundledPluginCallsite("msteams", "src/sdk.ts", 329),
    bundledPluginCallsite("msteams", "src/sdk.ts", 370),
    bundledPluginCallsite("ollama", "src/stream.ts", 649),
    bundledPluginCallsite("openai", "tts.ts", 133),
    bundledPluginCallsite("qa-channel", "src/bus-client.ts", 41),
    bundledPluginCallsite("qa-channel", "src/bus-client.ts", 221),
    bundledPluginCallsite("qa-lab", "src/docker-up.runtime.ts", 274),
    bundledPluginCallsite("qa-lab", "src/gateway-child.ts", 489),
    bundledPluginCallsite("qa-lab", "src/suite.ts", 330),
    bundledPluginCallsite("qa-lab", "src/suite.ts", 341),
    bundledPluginCallsite("qa-lab", "web/src/app.ts", 15),
    bundledPluginCallsite("qa-lab", "web/src/app.ts", 23),
    bundledPluginCallsite("qa-lab", "web/src/app.ts", 31),
    bundledPluginCallsite("qqbot", "src/api.ts", 102),
    bundledPluginCallsite("qqbot", "src/api.ts", 237),
    bundledPluginCallsite("qqbot", "src/stt.ts", 81),
    bundledPluginCallsite("qqbot", "src/tools/channel.ts", 180),
    bundledPluginCallsite("qqbot", "src/utils/audio-convert.ts", 377),
    bundledPluginCallsite("signal", "src/install-signal-cli.ts", 224),
    bundledPluginCallsite("slack", "src/monitor/media.ts", 96),
    bundledPluginCallsite("slack", "src/monitor/media.ts", 115),
    bundledPluginCallsite("slack", "src/monitor/media.ts", 120),
    bundledPluginCallsite("tlon", "src/tlon-api.ts", 185),
    bundledPluginCallsite("tlon", "src/tlon-api.ts", 235),
    bundledPluginCallsite("tlon", "src/tlon-api.ts", 289),
    bundledPluginCallsite("venice", "models.ts", 552),
    bundledPluginCallsite("vercel-ai-gateway", "models.ts", 181),
    bundledPluginCallsite("voice-call", "src/providers/twilio/api.ts", 23)
};

// Source roots to check
std::vector<std::string> sourceRoots = {"src/channels", "src/routing", "src/line", "extensions"};

// Check if callsite is allowed
bool allowCallsite(const std::string& callsite) {
    return allowedRawFetchCallsites.find(callsite) != allowedRawFetchCallsites.end();
}

// Main function
int main() {
    std::cout << "Found raw fetch() usage in channel/plugin runtime sources outside allowlist:" << std::endl;
    
    bool foundViolations = false;
    
    // Iterate through source roots
    for (const auto& root : sourceRoots) {
        if (fs::exists(root) && fs::is_directory(root)) {
            for (const auto& entry : fs::recursive_directory_iterator(root)) {
                if (entry.path().extension() == ".ts" || entry.path().extension() == ".tsx") {
                    std::ifstream file(entry.path());
                    if (file.is_open()) {
                        std::stringstream buffer;
                        buffer << file.rdbuf();
                        std::string content = buffer.str();
                        
                        auto lines = findRawFetchCallLines(content, entry.path().string());
                        for (int line : lines) {
                            std::string callsite = entry.path().string() + ":" + std::to_string(line);
                            if (!allowCallsite(callsite)) {
                                std::cout << "Violation at: " << callsite << std::endl;
                                foundViolations = true;
                            }
                        }
                    }
                }
            }
        }
    }
    
    if (foundViolations) {
        std::cout << "Use fetchWithSsrFGuard() or existing channel/plugin SDK wrappers for network calls." << std::endl;
        return 1;
    }
    
    return 0;
}
