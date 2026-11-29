// abstraction-provenance: {"artifact_sha256": "4eacc9eed930f16ca02c1c694cdf3f1d75dae4a7b97dd98a13bae173f088c43f", "source_sha256": "9e1571035b3437fe4d1a830b7a20217de22a01508d7fc92bfed5fd58b7738b33", "target_language": "cpp"}
// pplx-inject.mjs — portiert nach cpp
// Quelle: javascript, OpenClaw@main:scripts/pplx-tools/pplx-inject.mjs
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <vector>
#include <filesystem>
#include <cstdlib>
#include <cstdio>
#include <memory>
#include <stdexcept>
#include <algorithm>
#include <map>
#include <sstream>
#include <chrono>
#include <iomanip>

namespace fs = std::filesystem;

struct Cookie {
    std::string name;
    std::string value;
    std::string domain;
    std::string path;
    long long expires;
    bool httpOnly;
    bool secure;
    std::string sameSite;
};

std::string exec(const char* cmd) {
    std::array<char, 128> buffer;
    std::string result;
    std::unique_ptr<FILE, decltype(&pclose)> pipe(popen(cmd, "r"), pclose);
    if (!pipe) {
        throw std::runtime_error("popen() failed!");
    }
    while (fgets(buffer.data(), buffer.size(), pipe.get()) != nullptr) {
        result += buffer.data();
    }
    return result;
}

std::string getEnvVar(const std::string& key, const std::string& def = "") {
    const char* val = std::getenv(key.c_str());
    return val ? val : def;
}

std::vector<std::string> split(const std::string& str, const std::string& delim) {
    std::vector<std::string> tokens;
    size_t prev = 0, pos = 0;
    do {
        pos = str.find(delim, prev);
        if (pos == std::string::npos) pos = str.length();
        std::string token = str.substr(prev, pos-prev);
        if (!token.empty()) tokens.push_back(token);
        prev = pos + delim.length();
    } while (pos < str.length() && prev < str.length());
    return tokens;
}

std::string trim(const std::string& str) {
    const auto strBegin = str.find_first_not_of(" \t\n\r");
    if (strBegin == std::string::npos) return "";
    const auto strEnd = str.find_last_not_of(" \t\n\r");
    const auto strRange = strEnd - strBegin + 1;
    return str.substr(strBegin, strRange);
}

bool startsWith(const std::string& str, const std::string& prefix) {
    return str.rfind(prefix, 0) == 0;
}

bool endsWith(const std::string& str, const std::string& suffix) {
    return str.size() >= suffix.size() &&
           str.compare(str.size() - suffix.size(), suffix.size(), suffix) == 0;
}

std::string readFile(const std::string& path) {
    std::ifstream file(path);
    std::stringstream buffer;
    buffer << file.rdbuf();
    return buffer.str();
}

void writeFile(const std::string& path, const std::string& content) {
    std::ofstream file(path);
    file << content;
}

bool fileExists(const std::string& path) {
    return fs::exists(path);
}

void createDir(const std::string& path) {
    fs::create_directories(path);
}

std::string normSameSite(const std::string& s) {
    std::string lower = s;
    std::transform(lower.begin(), lower.end(), lower.begin(), ::tolower);
    if (lower == "no_restriction" || lower == "none") return "None";
    if (lower == "strict") return "Strict";
    return "Lax";
}

std::string getCurrentTimestamp() {
    auto now = std::chrono::system_clock::now();
    auto time_t = std::chrono::system_clock::to_time_t(now);
    std::stringstream ss;
    ss << std::put_time(std::gmtime(&time_t), "%Y-%m-%dT%H:%M:%SZ");
    return ss.str();
}

class Vault {
public:
    void set(const std::string& profile, const std::string& key, const std::string& value) {
        // In this simplified version, we're just writing to files directly
        // A real implementation would encrypt/store securely
        std::string dir = getEnvVar("HOME") + "/.perplexity/" + profile;
        createDir(dir);
        writeFile(dir + "/" + key, value);
    }
};

struct ProfilePaths {
    std::string dir;
    std::string modelsCache;
    std::string reinit;
};

ProfilePaths getProfilePaths(const std::string& profile) {
    std::string base = getEnvVar("HOME") + "/.perplexity/" + profile;
    return {base, base + "/models.json", base + "/reinit"};
}

void recordLoginSuccess(const std::string& profile, const std::map<std::string, std::string>& data) {
    // Simplified implementation - in reality this would store structured data
    ProfilePaths paths = getProfilePaths(profile);
    std::string content = "{";
    for (const auto& pair : data) {
        content += "\"" + pair.first + "\":\"" + pair.second + "\",";
    }
    content += "\"timestamp\":\"" + getCurrentTimestamp() + "\"}";
    writeFile(paths.dir + "/login-success.json", content);
}

int main(int argc, char* argv[]) {
    if (argc < 2) {
        std::cerr << "usage: pplx-inject <cookies-file>" << std::endl;
        return 1;
    }

    std::string PROFILE = getEnvVar("PERPLEXITY_PROFILE", "codespace");
    std::string EMAIL = getEnvVar("PPLX_EMAIL", "KarimKiki@gmx.de");
    std::string file = argv[1];

    // Locate the perplexity-user-mcp dist
    std::string DIST = getEnvVar("PPLX_DIST");
    if (DIST.empty() || !fileExists(DIST)) {
        try {
            std::string findCmd = "find \"$HOME/.npm/_npx\" -type d -path '*perplexity-user-mcp/dist' 2>/dev/null | head -1";
            DIST = trim(exec(findCmd.c_str()));
        } catch (...) {
            // Ignore exception
        }
    }
    if (DIST.empty() || !fileExists(DIST)) {
        std::cerr << "cannot locate perplexity-user-mcp/dist (set PPLX_DIST)" << std::endl;
        return 1;
    }

    // Read and parse cookies
    std::string text = trim(readFile(file));
    std::vector<Cookie> cookies;

    if (startsWith(text, "[") || startsWith(text, "{")) {
        // JSON parsing is complex in C++, so we'll simulate with simple logic
        // This is a very basic simulation - a real implementation would use a JSON library like nlohmann/json
        std::cerr << "JSON input not fully supported in this C++ translation" << std::endl;
        return 1;
    } else if (startsWith(text, "eyJ") && text.find("=") == std::string::npos && text.find(";") == std::string::npos) {
        Cookie c;
        c.name = "__Secure-next-auth.session-token";
        c.value = text;
        c.domain = ".perplexity.ai";
        c.path = "/";
        c.expires = -1;
        c.httpOnly = false;
        c.secure = true;
        c.sameSite = "Lax";
        cookies.push_back(c);
    } else {
        // Parse as Cookie header string
        std::vector<std::string> parts = split(text, ";");
        for (const auto& part : parts) {
            size_t eqPos = part.find('=');
            if (eqPos != std::string::npos) {
                std::string name = trim(part.substr(0, eqPos));
                std::string value = trim(part.substr(eqPos + 1));
                
                Cookie c;
                c.name = name;
                c.value = value;
                c.domain = ".perplexity.ai";
                c.path = "/";
                c.expires = -1;
                c.httpOnly = false;
                c.secure = true;
                c.sameSite = "Lax";
                cookies.push_back(c);
            }
        }
    }

    // Filter and normalize cookies
    std::vector<Cookie> filteredCookies;
    for (auto& c : cookies) {
        if (c.name.empty() || c.value.empty()) continue;
        if (!c.domain.empty() && c.domain.find("perplexity.ai") == std::string::npos) continue;
        
        if (c.domain.empty() || c.domain.find("perplexity") == std::string::npos) {
            c.domain = ".perplexity.ai";
        }
        
        c.sameSite = normSameSite(c.sameSite);
        if (c.secure != false) c.secure = true;
        
        filteredCookies.push_back(c);
    }
    
    cookies = filteredCookies;

    // Print parsed cookies
    std::cout << "Parsed " << cookies.size() << " perplexity.ai cookies: ";
    for (size_t i = 0; i < cookies.size(); ++i) {
        if (i > 0) std::cout << ", ";
        std::cout << cookies[i].name;
    }
    std::cout << std::endl;

    bool hasSessionToken = false;
    for (const auto& c : cookies) {
        if (c.name.find("__Secure-next-auth.session-token") != std::string::npos) {
            hasSessionToken = true;
            break;
        }
    }
    
    if (!hasSessionToken) {
        std::cout << "WARNING: no '__Secure-next-auth.session-token' — session likely won't authenticate." << std::endl;
    }

    // Save to vault
    ProfilePaths paths = getProfilePaths(PROFILE);
    if (!fileExists(paths.dir)) {
        createDir(paths.dir);
    }

    Vault vault;
    
    // Convert cookies to JSON string (simplified)
    std::string cookiesJson = "[";
    for (size_t i = 0; i < cookies.size(); ++i) {
        if (i > 0) cookiesJson += ",";
        cookiesJson += "{\"name\":\"" + cookies[i].name + "\",\"value\":\"" + cookies[i].value + 
                      "\",\"domain\":\"" + cookies[i].domain + "\",\"path\":\"" + cookies[i].path + 
                      "\",\"expires\":" + std::to_string(cookies[i].expires) + 
                      ",\"httpOnly\":" + (cookies[i].httpOnly ? "true" : "false") + 
                      ",\"secure\":" + (cookies[i].secure ? "true" : "false") + 
                      ",\"sameSite\":\"" + cookies[i].sameSite + "\"}";
    }
    cookiesJson += "]";
    
    vault.set(PROFILE, "cookies", cookiesJson);
    vault.set(PROFILE, "email", EMAIL);
    
    if (!fileExists(paths.modelsCache)) {
        writeFile(paths.modelsCache, "{\"models\": {}}");
    }
    
    std::map<std::string, std::string> loginData = {
        {"tier", "pro"},
        {"loginMode", "manual"},
        {"lastLogin", getCurrentTimestamp()}
    };
    recordLoginSuccess(PROFILE, loginData);
    
    writeFile(paths.reinit, std::to_string(std::time(nullptr)));
    
    std::cout << "OK: injected " << cookies.size() << " cookie(s) into vault profile '" << PROFILE << "'." << std::endl;
    
    return 0;
}
