// abstraction-provenance: {"artifact_sha256": "9ee62f9fea328daec6424520480aca75559e2fd98c0bce232dd21c73af80f8ac", "source_sha256": "969958657b3b071c8b5067af0ac0287ac68f3fbc6c5832a0339555e3a87d3357", "target_language": "cpp"}
// glossary.go — portiert nach cpp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/glossary.go
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <fstream>
#include <iostream>
#include <string>
#include <vector>
#include <nlohmann/json.hpp>

using json = nlohmann::json;

struct GlossaryEntry {
    std::string source;
    std::string target;
};

std::pair<std::vector<GlossaryEntry>, std::error_code> LoadGlossary(const std::string& path) {
    std::ifstream file(path);
    if (!file.is_open()) {
        // Prüfen, ob die Datei nicht existiert
        std::error_code ec;
        std::error_code file_exists_ec;
        std::ifstream test(path, std::ios::in);
        if (!test) {
            file_exists_ec = std::make_error_code(std::errc::no_such_file_or_directory);
            if (file_exists_ec == std::make_error_code(std::errc::no_such_file_or_directory)) {
                return {{}, std::error_code{}};
            }
        }
        return {{}, std::make_error_code(std::errc::io_error)};
    }

    std::string content((std::istreambuf_iterator<char>(file)), std::istreambuf_iterator<char>());
    file.close();

    try {
        json j = json::parse(content);
        std::vector<GlossaryEntry> entries;

        if (!j.is_array()) {
            return {{}, std::make_error_code(std::errc::invalid_argument)};
        }

        for (const auto& item : j) {
            GlossaryEntry entry;
            entry.source = item.value("source", "");
            entry.target = item.value("target", "");
            entries.push_back(entry);
        }

        return {entries, std::error_code{}};
    } catch (const json::parse_error& e) {
        return {{}, std::make_error_code(std::errc::invalid_argument)};
    } catch (...) {
        return {{}, std::make_error_code(std::errc::io_error)};
    }
}
