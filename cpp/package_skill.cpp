// abstraction-provenance: {"artifact_sha256": "9b276388cec1d885e5da6fbb225bd723e07400eb410e8efdbe637f27dd091d09", "source_sha256": "f290101073ee6a167f46edadda164d2c88affc03c554135fe101a4e422c44c22", "target_language": "cpp"}
// package_skill.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/skill-creator/scripts/package_skill.py
// auch in: OpenClaw@gateway2:skills/skill-creator/scripts/package_skill.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <filesystem>
#include <set>
#include <exception>
#include <fstream>
#include <sstream>
#include <algorithm>

// Forward declarations for functions that would need to be implemented
bool validate_skill(const std::filesystem::path& skill_path, std::string& message);
void create_zip(const std::filesystem::path& skill_path, const std::filesystem::path& skill_filename);

namespace fs = std::filesystem;

/**
 * Check if a path is within a root directory
 */
bool is_within(const fs::path& path, const fs::path& root) {
    try {
        auto rel = fs::relative(path, root);
        return !rel.empty() && rel.native()[0] != '.';
    } catch (...) {
        return false;
    }
}

/**
 * Package a skill folder into a .skill file.
 *
 * @param skill_path Path to the skill folder
 * @param output_dir Optional output directory for the .skill file (defaults to current directory)
 * @return Path to the created .skill file, or empty path if error
 */
fs::path package_skill(const fs::path& skill_path, const fs::path& output_dir = "") {
    // Resolve the skill path
    fs::path resolved_skill_path = fs::absolute(skill_path);

    // Validate skill folder exists
    if (!fs::exists(resolved_skill_path)) {
        std::cerr << "[ERROR] Skill folder not found: " << resolved_skill_path << std::endl;
        return "";
    }

    if (!fs::is_directory(resolved_skill_path)) {
        std::cerr << "[ERROR] Path is not a directory: " << resolved_skill_path << std::endl;
        return "";
    }

    // Validate SKILL.md exists
    fs::path skill_md = resolved_skill_path / "SKILL.md";
    if (!fs::exists(skill_md)) {
        std::cerr << "[ERROR] SKILL.md not found in " << resolved_skill_path << std::endl;
        return "";
    }

    // Run validation before packaging
    std::cout << "Validating skill..." << std::endl;
    std::string validation_message;
    bool valid = validate_skill(resolved_skill_path, validation_message);
    if (!valid) {
        std::cerr << "[ERROR] Validation failed: " << validation_message << std::endl;
        std::cerr << "   Please fix the validation errors before packaging." << std::endl;
        return "";
    }
    std::cout << "[OK] " << validation_message << "\n" << std::endl;

    // Determine output location
    std::string skill_name = resolved_skill_path.filename().string();
    fs::path output_path;
    if (!output_dir.empty()) {
        output_path = fs::absolute(output_dir);
        fs::create_directories(output_path);
    } else {
        output_path = fs::current_path();
    }

    fs::path skill_filename = output_path / (skill_name + ".skill");

    const std::set<std::string> EXCLUDED_DIRS = {".git", ".svn", ".hg", "__pycache__", "node_modules"};

    // Create the .skill file (zip format)
    try {
        create_zip(resolved_skill_path, skill_filename);
        
        std::cout << "\n[OK] Successfully packaged skill to: " << skill_filename << std::endl;
        return skill_filename;

    } catch (const std::exception& e) {
        std::cerr << "[ERROR] Error creating .skill file: " << e.what() << std::endl;
        return "";
    }
}

int main(int argc, char* argv[]) {
    if (argc < 2) {
        std::cout << "Usage: package_skill <path/to/skill-folder> [output-directory]" << std::endl;
        std::cout << "\nExample:" << std::endl;
        std::cout << "  package_skill skills/public/my-skill" << std::endl;
        std::cout << "  package_skill skills/public/my-skill ./dist" << std::endl;
        return 1;
    }

    fs::path skill_path = argv[1];
    fs::path output_dir = (argc > 2) ? argv[2] : "";

    std::cout << "Packaging skill: " << skill_path << std::endl;
    if (!output_dir.empty()) {
        std::cout << "   Output directory: " << output_dir << std::endl;
    }
    std::cout << std::endl;

    fs::path result = package_skill(skill_path, output_dir);

    if (!result.empty()) {
        return 0;
    } else {
        return 1;
    }
}
