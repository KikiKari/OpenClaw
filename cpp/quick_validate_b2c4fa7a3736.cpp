// abstraction-provenance: {"artifact_sha256": "633a0df871996ae277e7f93bfb180b3c9bc3629e64a9a490e8c9cbcdd8957637", "source_sha256": "3e3cdceba2daa893e260551c8c5f09937f94be1153307185c7fc7c24c0896750", "target_language": "cpp"}
// quick_validate.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/skill-creator/scripts/quick_validate.py
// auch in: OpenClaw@gateway2:skills/skill-creator/scripts/quick_validate.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <vector>
#include <set>
#include <regex>
#include <filesystem>
#include <cctype>
#include <algorithm>

namespace fs = std::filesystem;

const int MAX_SKILL_NAME_LENGTH = 64;

std::vector<std::string> split_lines(const std::string& str) {
    std::vector<std::string> lines;
    std::size_t start = 0;
    std::size_t end = str.find('\n');
    while (end != std::string::npos) {
        lines.push_back(str.substr(start, end - start));
        start = end + 1;
        end = str.find('\n', start);
    }
    lines.push_back(str.substr(start));
    return lines;
}

std::string extract_frontmatter(const std::string& content) {
    auto lines = split_lines(content);
    if (lines.empty() || lines[0].find("---") != 0) {
        return "";
    }
    for (size_t i = 1; i < lines.size(); ++i) {
        if (lines[i].find("---") == 0) {
            std::string frontmatter;
            for (size_t j = 1; j < i; ++j) {
                frontmatter += lines[j];
                if (j < i - 1) frontmatter += '\n';
            }
            return frontmatter;
        }
    }
    return "";
}

std::pair<bool, std::string> parse_simple_frontmatter(const std::string& frontmatter_text, std::map<std::string, std::string>& parsed) {
    std::string current_key;
    auto lines = split_lines(frontmatter_text);
    for (const auto& raw_line : lines) {
        std::string stripped = raw_line;
        // trim left
        stripped.erase(stripped.begin(), std::find_if(stripped.begin(), stripped.end(), [](int ch) {
            return !std::isspace(ch);
        }));
        // trim right
        stripped.erase(std::find_if(stripped.rbegin(), stripped.rend(), [](int ch) {
            return !std::isspace(ch);
        }).base(), stripped.end());

        if (stripped.empty() || stripped[0] == '#') {
            continue;
        }

        bool is_indented = !raw_line.empty() && std::isspace(raw_line[0]);
        if (is_indented) {
            if (current_key.empty()) {
                return {false, "Invalid indentation at beginning"};
            }
            if (!parsed[current_key].empty()) {
                parsed[current_key] += "\n" + stripped;
            } else {
                parsed[current_key] = stripped;
            }
            continue;
        }

        size_t colon_pos = stripped.find(':');
        if (colon_pos == std::string::npos) {
            return {false, "Missing colon in key-value pair"};
        }

        std::string key = stripped.substr(0, colon_pos);
        std::string value = stripped.substr(colon_pos + 1);

        // trim key and value
        key.erase(key.begin(), std::find_if(key.begin(), key.end(), [](int ch) { return !std::isspace(ch); }));
        key.erase(std::find_if(key.rbegin(), key.rend(), [](int ch) { return !std::isspace(ch); }).base(), key.end());

        value.erase(value.begin(), std::find_if(value.begin(), value.end(), [](int ch) { return !std::isspace(ch); }));
        value.erase(std::find_if(value.rbegin(), value.rend(), [](int ch) { return !std::isspace(ch); }).base(), value.end());

        if (key.empty()) {
            return {false, "Empty key"};
        }

        // remove surrounding quotes
        if ((value.size() >= 2) && 
            ((value[0] == '"' && value[value.size()-1] == '"') ||
             (value[0] == '\'' && value[value.size()-1] == '\''))) {
            value = value.substr(1, value.size() - 2);
        }

        parsed[key] = value;
        current_key = key;
    }
    return {true, ""};
}

std::pair<bool, std::string> validate_skill(const std::string& skill_path_str) {
    fs::path skill_path(skill_path_str);
    fs::path skill_md = skill_path / "SKILL.md";

    if (!fs::exists(skill_md)) {
        return {false, "SKILL.md not found"};
    }

    std::ifstream file(skill_md);
    if (!file.is_open()) {
        return {false, "Could not read SKILL.md"};
    }

    std::string content((std::istreambuf_iterator<char>(file)), std::istreambuf_iterator<char>());
    file.close();

    std::string frontmatter_text = extract_frontmatter(content);
    if (frontmatter_text.empty()) {
        return {false, "Invalid frontmatter format"};
    }

    std::map<std::string, std::string> frontmatter;
    auto [parse_ok, parse_err] = parse_simple_frontmatter(frontmatter_text, frontmatter);
    if (!parse_ok) {
        return {false, "Invalid YAML in frontmatter: unsupported syntax without PyYAML installed"};
    }

    std::set<std::string> allowed_properties = {"name", "description", "license", "allowed-tools", "metadata"};
    std::set<std::string> unexpected_keys;
    for (const auto& [key, _] : frontmatter) {
        if (allowed_properties.find(key) == allowed_properties.end()) {
            unexpected_keys.insert(key);
        }
    }

    if (!unexpected_keys.empty()) {
        std::string allowed;
        for (const auto& prop : allowed_properties) {
            if (!allowed.empty()) allowed += ", ";
            allowed += prop;
        }
        std::string unexpected;
        for (const auto& key : unexpected_keys) {
            if (!unexpected.empty()) unexpected += ", ";
            unexpected += key;
        }
        return {false, "Unexpected key(s) in SKILL.md frontmatter: " + unexpected + ". Allowed properties are: " + allowed};
    }

    if (frontmatter.find("name") == frontmatter.end()) {
        return {false, "Missing 'name' in frontmatter"};
    }
    if (frontmatter.find("description") == frontmatter.end()) {
        return {false, "Missing 'description' in frontmatter"};
    }

    std::string name = frontmatter["name"];
    if (!name.empty()) {
        if (!std::regex_match(name, std::regex("^[a-z0-9-]+$"))) {
            return {false, "Name '" + name + "' should be hyphen-case (lowercase letters, digits, and hyphens only)"};
        }
        if (name[0] == '-' || name[name.size()-1] == '-' || name.find("--") != std::string::npos) {
            return {false, "Name '" + name + "' cannot start/end with hyphen or contain consecutive hyphens"};
        }
        if (name.length() > MAX_SKILL_NAME_LENGTH) {
            return {false, "Name is too long (" + std::to_string(name.length()) + " characters). Maximum is " + std::to_string(MAX_SKILL_NAME_LENGTH) + " characters."};
        }
    }

    std::string description = frontmatter["description"];
    if (!description.empty()) {
        if (description.find('<') != std::string::npos || description.find('>') != std::string::npos) {
            return {false, "Description cannot contain angle brackets (< or >)"};
        }
        if (description.length() > 1024) {
            return {false, "Description is too long (" + std::to_string(description.length()) + " characters). Maximum is 1024 characters."};
        }
    }

    return {true, "Skill is valid!"};
}

int main(int argc, char* argv[]) {
    if (argc != 2) {
        std::cout << "Usage: " << argv[0] << " <skill_directory>" << std::endl;
        return 1;
    }

    auto [valid, message] = validate_skill(argv[1]);
    std::cout << message << std::endl;
    return valid ? 0 : 1;
}
