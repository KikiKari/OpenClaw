// abstraction-provenance: {"artifact_sha256": "f0c6b71b68cc9978c34c107a195bf59978ca9da2cce2fb469db32d9207d1a874", "source_sha256": "b57d840ae8f4e93873b629fba6fcf02bb0383bc628d421377cbb58e477d44a7e", "target_language": "cpp"}
// build.mjs — portiert nach cpp
// Quelle: javascript, OpenClaw@gateway1:.web/build.mjs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <filesystem>

// Function to read a file into a string
std::string readFile(const std::string& path) {
    std::ifstream file(path);
    std::string content((std::istreambuf_iterator<char>(file)), std::istreambuf_iterator<char>());
    return content;
}

// Function to write a string to a file
void writeFile(const std::string& path, const std::string& content) {
    std::ofstream file(path);
    file << content;
}

// Function to escape HTML special characters
std::string escape(const std::string& text) {
    std::string result = text;
    // Replace & first to avoid double escaping
    size_t pos = 0;
    while ((pos = result.find("&", pos)) != std::string::npos) {
        result.replace(pos, 1, "&amp;");
        pos += 5;
    }
    pos = 0;
    while ((pos = result.find("<", pos)) != std::string::npos) {
        result.replace(pos, 1, "&lt;");
        pos += 4;
    }
    pos = 0;
    while ((pos = result.find(">", pos)) != std::string::npos) {
        result.replace(pos, 1, "&gt;");
        pos += 4;
    }
    pos = 0;
    while ((pos = result.find("\"", pos)) != std::string::npos) {
        result.replace(pos, 1, "&quot;");
        pos += 6;
    }
    pos = 0;
    while ((pos = result.find("'", pos)) != std::string::npos) {
        result.replace(pos, 1, "&#39;");
        pos += 5;
    }
    return result;
}

int main() {
    try {
        // Read the README.md file
        std::string readme = readFile("README.md");
        
        // Escape the readme content for HTML
        std::string escapedReadme = escape(readme);
        
        // Create the HTML content
        std::string html = 
            "<!doctype html>\n"
            "<html lang=\"de\">\n"
            "<head>\n"
            "  <meta charset=\"utf-8\">\n"
            "  <meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">\n"
            "  <title>OpenClaw · Gateway 1</title>\n"
            "  <style>\n"
            "    body{font:16px/1.6 system-ui,sans-serif;background:#0b1422;color:#e9eef7;margin:0}\n"
            "    main{max-width:1000px;margin:auto;padding:2rem}\n"
            "    nav{display:flex;gap:1rem;flex-wrap:wrap}\n"
            "    a{color:#8ee6da}\n"
            "    pre{white-space:pre-wrap;overflow-wrap:anywhere;font:inherit;background:#142238;border:1px solid #304158;border-radius:8px;padding:1.5rem}\n"
            "  </style>\n"
            "</head>\n"
            "<body><main>\n"
            "  <h1>OpenClaw · Gateway 1</h1>\n"
            "  <nav aria-label=\"Branches\">\n"
            "    <a href=\"https://github.com/KikiKari/OpenClaw/tree/main\">main</a>\n"
            "    <a href=\"https://github.com/KikiKari/OpenClaw/tree/gateway1\">gateway1</a>\n"
            "    <a href=\"https://github.com/KikiKari/OpenClaw/tree/gateway1-abstractions\">gateway1-abstractions</a>\n"
            "  </nav>\n"
            "  <h2>README</h2><pre>" + escapedReadme + "</pre>\n"
            "</main></body></html>";
        
        // Create dist directory
        std::filesystem::create_directories("dist");
        
        // Write the HTML file
        writeFile("dist/index.html", html);
        
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }
    
    return 0;
}
