// abstraction-provenance: {"artifact_sha256": "ddb1e88d7b35192f86e55eb6db86ff5ef8d3aa6ff03653e680e2552366e47c5d", "source_sha256": "eb21431dabeaafc82a1e3ccf24278616e46ed082eca1de4d328c758ee82ee2c7", "target_language": "cpp"}
// language_validator.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/scripting-utils/scripts/language_validator.py
// auch in: OpenClaw@gateway2:skills/scripting-utils/scripts/language_validator.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <map>
#include <filesystem>
#include <optional>
#include <stdexcept>
#include <chrono>
#include <thread>
#include <cstdlib>
#include <cstdio>

namespace fs = std::filesystem;

/**
 * Multi-language script validator supporting 8+ languages.
 * WebSearch integration for documentation lookup.
 */

struct ValidationResult {
    std::string language;
    bool valid;
    std::vector<std::string> errors;
    std::vector<std::string> warnings;
    std::optional<std::string> doc_url;
};

class LanguageValidator {
private:
    struct LanguageConfig {
        std::string cmd;
        std::vector<std::string> args;
        std::optional<std::string> linter;
    };

    static const std::map<std::string, LanguageConfig> LANGUAGES;

    std::string language;
    bool use_websearch;
    LanguageConfig config;

public:
    LanguageValidator(const std::string& lang, bool use_web = true) 
        : language(lang), use_websearch(use_web) {
        // Convert to lowercase
        std::transform(language.begin(), language.end(), language.begin(), ::tolower);
        
        auto it = LANGUAGES.find(language);
        if (it == LANGUAGES.end()) {
            throw std::invalid_argument("Unsupported language: " + lang);
        }
        config = it->second;
    }

    ValidationResult validate(const fs::path& script_path) {
        /** Validate a script file. */
        std::vector<std::string> errors;
        std::vector<std::string> warnings;

        // Syntax check
        try {
            std::vector<std::string> command = {config.cmd};
            command.insert(command.end(), config.args.begin(), config.args.end());
            command.push_back(script_path.string());

            std::string output, error;
            int return_code = run_command(command, output, error);

            if (return_code != 0) {
                errors.push_back(error);
            }
        } catch (const std::runtime_error& e) {
            if (std::string(e.what()) == "timeout") {
                errors.push_back("Validation timeout");
            } else {
                errors.push_back("Command not found: " + config.cmd);
                if (use_websearch) {
                    auto doc_url = fetch_docs();
                    return {language, false, errors, warnings, doc_url};
                }
            }
        }

        // Linter check if available
        if (config.linter.has_value()) {
            auto linter_warnings = run_linter(script_path);
            warnings.insert(warnings.end(), linter_warnings.begin(), linter_warnings.end());
        }

        return {language, errors.empty(), errors, warnings, std::nullopt};
    }

private:
    int run_command(const std::vector<std::string>& cmd, std::string& output, std::string& error, int timeout_sec = 30) {
        // Create command string
        std::string command_str;
        for (size_t i = 0; i < cmd.size(); ++i) {
            if (i > 0) command_str += " ";
            command_str += "\"" + cmd[i] + "\"";
        }
        command_str += " 2>&1";

        // Execute with timeout simulation (basic implementation)
        auto start = std::chrono::steady_clock::now();
        
        FILE* pipe = popen(command_str.c_str(), "r");
        if (!pipe) {
            throw std::runtime_error("Failed to execute command");
        }

        char buffer[1024];
        output.clear();
        while (fgets(buffer, sizeof(buffer), pipe) != nullptr) {
            output += buffer;
        }

        // Check for timeout
        auto end = std::chrono::steady_clock::now();
        auto duration = std::chrono::duration_cast<std::chrono::seconds>(end - start).count();
        if (duration > timeout_sec) {
            pclose(pipe);
            throw std::runtime_error("timeout");
        }

        int return_code = pclose(pipe);
        error = output; // In this context, we treat all output as potential error
        return return_code;
    }

    std::vector<std::string> run_linter(const fs::path& script_path) {
        /** Run language-specific linter. */
        std::string linter = config.linter.value();
        std::vector<std::string> warnings;

        try {
            std::vector<std::string> command;
            if (linter == "shellcheck") {
                command = {"shellcheck", "-f", "gcc", script_path.string()};
            } else if (linter == "pylint") {
                command = {"pylint", "--output-format=parseable", script_path.string()};
            } else {
                return warnings;
            }

            std::string output, error;
            int return_code = run_command(command, output, error);

            if (!output.empty()) {
                size_t start = 0;
                size_t end;
                while ((end = output.find('\n', start)) != std::string::npos) {
                    warnings.push_back(output.substr(start, end - start));
                    start = end + 1;
                }
                if (start < output.length()) {
                    warnings.push_back(output.substr(start));
                }
            }
        } catch (const std::runtime_error&) {
            warnings.push_back("Linter not installed: " + linter);
        }

        return warnings;
    }

    std::optional<std::string> fetch_docs() {
        /** Fetch documentation URL via WebSearch if enabled. */
        if (!use_websearch) {
            return std::nullopt;
        }

        // Return known good documentation URLs
        static const std::map<std::string, std::string> docs = {
            {"powershell", "https://docs.microsoft.com/powershell/"},
            {"raku", "https://docs.raku.org/"},
            {"tcl", "https://www.tcl.tk/"}
        };

        auto it = docs.find(language);
        if (it != docs.end()) {
            return it->second;
        }
        return std::nullopt;
    }
};

// Static member definition
const std::map<std::string, LanguageValidator::LanguageConfig> LanguageValidator::LANGUAGES = {
    {"bash", {"bash", {"-n"}, "shellcheck"}},
    {"sh", {"sh", {"-n"}, "shellcheck"}},
    {"python", {"python3", {"-m", "py_compile"}, "pylint"}},
    {"perl", {"perl", {"-c"}, "perlcritic"}},
    {"raku", {"raku", {"-c"}, std::nullopt}},
    {"powershell", {"pwsh", {"-Command", "Get-Command"}, std::nullopt}},
    {"javascript", {"node", {"--check"}, "eslint"}},
    {"tcl", {"tclsh", {}, std::nullopt}}
};

void print_help(const char* program_name) {
    std::cout << "Usage: " << program_name << " [OPTIONS] SCRIPT\n"
              << "Validate scripts in multiple languages\n\n"
              << "Options:\n"
              << "  --lang LANGUAGE     Language (bash/python/perl/etc.)\n"
              << "  --no-websearch      Disable WebSearch\n"
              << "  --help              Show this message and exit\n";
}

int main(int argc, char* argv[]) {
    std::string lang;
    fs::path script_path;
    bool use_websearch = true;

    // Simple argument parsing
    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "--help") {
            print_help(argv[0]);
            return 0;
        } else if (arg == "--lang" && i + 1 < argc) {
            lang = argv[++i];
        } else if (arg == "--no-websearch") {
            use_websearch = false;
        } else if (script_path.empty() && arg.substr(0, 2) != "--") {
            script_path = arg;
        }
    }

    if (script_path.empty() || lang.empty()) {
        std::cerr << "Error: Both script path and language are required.\n";
        print_help(argv[0]);
        return 1;
    }

    if (!fs::exists(script_path)) {
        std::cerr << "Error: Script file does not exist: " << script_path << "\n";
        return 1;
    }

    try {
        LanguageValidator validator(lang, use_websearch);
        ValidationResult result = validator.validate(script_path);

        std::cout << "Language: " << result.language << "\n";
        std::cout << "Valid: " << (result.valid ? "true" : "false") << "\n";
        
        if (!result.errors.empty()) {
            std::cout << "Errors: " << result.errors.size() << "\n";
            for (size_t i = 0; i < std::min(size_t(5), result.errors.size()); ++i) {
                std::cout << "  - " << result.errors[i] << "\n";
            }
        }
        
        if (!result.warnings.empty()) {
            std::cout << "Warnings: " << result.warnings.size() << "\n";
            for (size_t i = 0; i < std::min(size_t(5), result.warnings.size()); ++i) {
                std::cout << "  - " << result.warnings[i] << "\n";
            }
        }
        
        if (result.doc_url.has_value()) {
            std::cout << "Docs: " << result.doc_url.value() << "\n";
        }

        return result.valid ? 0 : 1;
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << "\n";
        return 1;
    }
}
