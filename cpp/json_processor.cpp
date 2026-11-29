// abstraction-provenance: {"artifact_sha256": "64ce4fa892de8a3d8694193d23a702e8e75361dbf7b93737ac1285b9bd10eeb8", "source_sha256": "f68a161573356fe83ce98ebe454cffaef6896f81d310cd932a9847500e671f9b", "target_language": "cpp"}
// json_processor.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/json-utils/scripts/json_processor.py
// auch in: OpenClaw@gateway2:skills/json-utils/scripts/json_processor.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <fstream>
#include <sstream>
#include <regex>
#include <exception>
#include <optional>
#include <vector>
#include <nlohmann/json.hpp>

using json = nlohmann::json;

// Base exception for JSON processing errors
class JSONProcessingError : public std::exception {
private:
    std::string message;
public:
    JSONProcessingError(const std::string& msg) : message(msg) {}
    const char* what() const noexcept override {
        return message.c_str();
    }
};

// Raised when JSON validation fails
class JSONValidationError : public JSONProcessingError {
public:
    JSONValidationError(const std::string& msg) : JSONProcessingError(msg) {}
};

// Raised when JSON repair fails
class JSONRepairError : public JSONProcessingError {
public:
    JSONRepairError(const std::string& msg) : JSONProcessingError(msg) {}
};

/**
 * Repariert häufige JSON-Fehler aus LLM-Outputs.
 *
 * Behebt:
 * - Trailing commas
 * - Einzelne statt doppelte Quotes
 * - JavaScript-Style Kommentare
 * - Unescaped Zeilenumbrüche in Strings
 */
std::string repair_json_string(const std::string& raw_json) {
    std::string cleaned = raw_json;
    
    // Entferne führende und nachfolgende Leerzeichen
    cleaned = std::regex_replace(cleaned, std::regex("^\\s+|\\s+$"), "");
    
    // Entferne JavaScript-Kommentare
    cleaned = std::regex_replace(cleaned, std::regex("//.*?\\n"), "\n");
    cleaned = std::regex_replace(cleaned, std::regex("/\\*.*?\\*/"), "", std::regex_constants::match_any);
    
    // Entferne trailing commas vor ] oder }
    cleaned = std::regex_replace(cleaned, std::regex(",(\\s*[}\\]])"), "$1");
    
    return cleaned;
}

/**
 * Parst JSON-String mit optionaler automatischer Reparatur.
 *
 * @param raw_input: Der zu parsende JSON-String
 * @param repair: Ob JSON-Reparatur versucht werden soll (default: true)
 *
 * @return Geparstes JSON-Objekt
 *
 * @throws JSONProcessingError: Wenn Parsing fehlschlägt
 */
json parse_json(const std::string& raw_input, bool repair = true) {
    std::string input = raw_input;
    // Entferne führende und nachfolgende Leerzeichen
    input = std::regex_replace(input, std::regex("^\\s+|\\s+$"), "");
    
    // Versuche zuerst direktes Parsing
    try {
        return json::parse(input);
    } catch (const json::parse_error&) {
        // Ignoriere Parse-Fehler und fahre fort
    }
    
    // Extrahiere JSON aus Markdown-Code-Blöcken
    if (input.find("```") != std::string::npos) {
        std::regex patterns[] = {
            std::regex(R"( ```json\s*(.*?)\s*``` )", std::regex_constants::icase),
            std::regex(R"( ```\s*(\{.*?\})\s*``` )", std::regex_constants::dotall),
            std::regex(R"( ```\s*(\[.*?\])\s*``` )", std::regex_constants::dotall)
        };
        
        for (const auto& pattern : patterns) {
            std::smatch matches;
            std::string::const_iterator searchStart(input.cbegin());
            while (std::regex_search(searchStart, input.cend(), matches, pattern)) {
                try {
                    return json::parse(matches[1].str());
                } catch (const json::parse_error&) {
                    searchStart = matches.suffix().first;
                }
            }
        }
    }
    
    // Versuche Reparatur
    if (repair) {
        try {
            std::string repaired = repair_json_string(input);
            return json::parse(repaired);
        } catch (const json::parse_error& e) {
            throw JSONProcessingError("Could not parse JSON even after repair: " + std::string(e.what()));
        }
    }
    
    throw JSONProcessingError("Could not parse JSON");
}

/**
 * Parst JSON und validiert gegen ein Schema (vereinfacht).
 *
 * @param raw_input: Der zu parsende JSON-String
 * @param repair: Ob JSON-Reparatur versucht werden soll
 *
 * @return Validiertes JSON-Objekt
 *
 * @throws JSONValidationError: Wenn Validierung fehlschlägt
 */
json parse_and_validate(const std::string& raw_input, bool repair = true) {
    try {
        return parse_json(raw_input, repair);
    } catch (const JSONProcessingError& e) {
        throw JSONValidationError("JSON parsing failed: " + std::string(e.what()));
    }
}

/**
 * Validiert einen OpenClaw/Tool-Call JSON.
 *
 * @param raw_json: Der Tool-Call JSON-String
 * @param tool_name: Optionaler erwarteter Tool-Name
 *
 * @return Validiertes Tool-Call Dict
 */
json validate_tool_call(const std::string& raw_json, const std::optional<std::string>& tool_name = std::nullopt) {
    json tool_call;
    try {
        tool_call = parse_and_validate(raw_json, true);
    } catch (const JSONProcessingError& e) {
        throw JSONValidationError("JSON parsing failed: " + std::string(e.what()));
    }
    
    if (!tool_call.contains("tool")) {
        throw JSONValidationError("Missing required field 'tool'");
    }
    
    if (tool_name.has_value() && tool_call["tool"] != tool_name.value()) {
        throw JSONValidationError("Expected tool '" + tool_name.value() + "', got '" + tool_call["tool"].get<std::string>() + "'");
    }
    
    json result;
    result["tool"] = tool_call["tool"];
    result["arguments"] = tool_call.value("arguments", json::object());
    result["reasoning"] = tool_call.value("reasoning", nullptr);
    
    return result;
}

/**
 * Sicheres JSON-Parsing mit Fallback auf Default-Wert.
 *
 * @param raw_input: Der zu parsende JSON-String
 * @param default_value: Rückgabewert bei Fehlschlag (default: null)
 * @param repair: Ob Reparatur versucht werden soll
 *
 * @return Geparstes Objekt oder Default-Wert
 */
json safe_json_loads(const std::string& raw_input, const json& default_value = nullptr, bool repair = true) {
    try {
        return parse_json(raw_input, repair);
    } catch (const JSONProcessingError&) {
        return default_value;
    }
}

/**
 * Extrahiert alle JSON-Objekte aus einem Text.
 *
 * @param text: Text, der JSON-Objekte enthalten könnte
 *
 * @return Liste aller gefundenen und geparsten JSON-Objekte
 */
std::vector<json> extract_json_from_text(const std::string& text) {
    std::vector<json> results;
    
    // Pattern für JSON-Objekte und Arrays
    std::regex patterns[] = {
        std::regex(R"(\{[^{}]*(?:\{[^{}]*\}[^{}]*)*\})", std::regex_constants::optimize), // Objekte
        std::regex(R"(\[[^\[\]]*(?:\[[^\[\]*\][^\[\]]*)*\])", std::regex_constants::optimize)  // Arrays
    };
    
    for (const auto& pattern : patterns) {
        std::smatch matches;
        std::string::const_iterator searchStart(text.cbegin());
        while (std::regex_search(searchStart, text.cend(), matches, pattern)) {
            try {
                json parsed = parse_json(matches[0].str(), true);
                results.push_back(parsed);
            } catch (const JSONProcessingError&) {
                // Ignoriere ungültige Treffer
            }
            searchStart = matches.suffix().first;
        }
    }
    
    return results;
}

int main(int argc, char* argv[]) {
    if (argc < 2) {
        std::cerr << "Usage: " << argv[0] << " <input> [--file] [--repair|--no-repair] [--pretty]" << std::endl;
        return 1;
    }
    
    std::string input_arg = argv[1];
    bool is_file = false;
    bool repair = true;
    bool pretty = false;
    
    // Einfache Argumentverarbeitung
    for (int i = 2; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "--file" || arg == "-f") {
            is_file = true;
        } else if (arg == "--repair" || arg == "-r") {
            repair = true;
        } else if (arg == "--no-repair") {
            repair = false;
        } else if (arg == "--pretty" || arg == "-p") {
            pretty = true;
        }
    }
    
    try {
        std::string content;
        if (is_file) {
            std::ifstream file(input_arg);
            if (!file.is_open()) {
                throw JSONProcessingError("Could not open file: " + input_arg);
            }
            std::stringstream buffer;
            buffer << file.rdbuf();
            content = buffer.str();
        } else {
            content = input_arg;
        }
        
        json result = parse_json(content, repair);
        
        if (pretty) {
            std::cout << result.dump(2) << std::endl;
        } else {
            std::cout << result.dump() << std::endl;
        }
        
    } catch (const JSONProcessingError& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    } catch (const std::exception& e) {
        std::cerr << "Unexpected error: " << e.what() << std::endl;
        return 1;
    }
    
    return 0;
}
