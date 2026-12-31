// abstraction-provenance: {"artifact_sha256": "a6de9961ff6f67e4624b1b684fb26f7f7e1de6715baa151cee5c96a542ec0e1e", "source_sha256": "3c225928c07272d97d9f90c9c2134a117467308ab5be4a60ac9e89701f38b3e9", "target_language": "cpp"}
// generated-output-utils.mjs — portiert nach cpp
// Quelle: javascript, Manager: generated-output-utils.mjs
// Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

#include <filesystem>
#include <fstream>
#include <functional>
#include <iostream>
#include <optional>
#include <stdexcept>
#include <string>
#include <vector>

namespace generated_output_utils {

namespace fs = std::filesystem;

struct WriteGeneratedOutputParams {
    fs::path repoRoot;
    fs::path outputPath;
    std::string next;
    bool check = false;
};

struct GeneratedOutputResult {
    bool changed;
    bool wrote;
    fs::path outputPath;
};

struct ReportGeneratedOutputParams {
    std::string importMetaUrl;
    std::string label;
    std::function<GeneratedOutputResult(bool)> run;
    std::vector<std::string> processArgv;
};

inline int processExitCode = 0;

inline fs::path resolvePath(const fs::path& repoRoot, const fs::path& outputPath) {
    const fs::path combined = outputPath.is_absolute() ? outputPath : repoRoot / outputPath;
    return fs::absolute(combined).lexically_normal();
}

inline std::optional<std::string> readIfExists(const fs::path& path) {
    std::ifstream input(path, std::ios::binary);
    if (!input) {
        if (!fs::exists(path)) {
            return std::nullopt;
        }
        throw std::runtime_error("Unable to read file: " + path.string());
    }

    return std::string(std::istreambuf_iterator<char>(input), std::istreambuf_iterator<char>());
}

inline bool writeTextFileIfChanged(const fs::path& path, const std::string& text) {
    const auto current = readIfExists(path);
    if (current && *current == text) {
        return false;
    }

    const fs::path parent = path.parent_path();
    if (!parent.empty()) {
        fs::create_directories(parent);
    }

    std::ofstream output(path, std::ios::binary | std::ios::trunc);
    if (!output) {
        throw std::runtime_error("Unable to write file: " + path.string());
    }

    output.write(text.data(), static_cast<std::streamsize>(text.size()));
    if (!output) {
        throw std::runtime_error("Unable to write file: " + path.string());
    }

    return true;
}

inline GeneratedOutputResult writeGeneratedOutput(const WriteGeneratedOutputParams& params) {
    const fs::path outputPath = resolvePath(params.repoRoot, params.outputPath);
    const auto current = readIfExists(outputPath);
    const bool changed = !current || *current != params.next;

    if (params.check) {
        return {changed, false, outputPath};
    }

    return {changed, writeTextFileIfChanged(outputPath, params.next), outputPath};
}

inline bool isUrlSafePathByte(unsigned char byte) {
    if ((byte >= 'a' && byte <= 'z') ||
        (byte >= 'A' && byte <= 'Z') ||
        (byte >= '0' && byte <= '9')) {
        return true;
    }

    switch (byte) {
        case '-':
        case '.':
        case '_':
        case '~':
        case '/':
        case '!':
        case '$':
        case '&':
        case '\'':
        case '(':
        case ')':
        case '*':
        case '+':
        case ',':
        case ';':
        case '=':
        case ':':
        case '@':
            return true;
        default:
            return false;
    }
}

inline std::string pathToFileUrl(const fs::path& inputPath) {
    const std::string absolutePath = fs::absolute(inputPath).lexically_normal().generic_string();
    static constexpr char hex[] = "0123456789ABCDEF";

    std::string encoded;
    encoded.reserve(absolutePath.size());
    for (unsigned char byte : absolutePath) {
        if (isUrlSafePathByte(byte)) {
            encoded.push_back(static_cast<char>(byte));
        } else {
            encoded.push_back('%');
            encoded.push_back(hex[byte >> 4]);
            encoded.push_back(hex[byte & 0x0F]);
        }
    }

    return "file://" + (absolutePath.empty() || absolutePath.front() != '/' ? "/" : "") + encoded;
}

inline void reportGeneratedOutputCli(const ReportGeneratedOutputParams& params) {
    const std::string scriptPath =
        params.processArgv.size() > 1 ? params.processArgv[1] : std::string();

    if (params.importMetaUrl != pathToFileUrl(scriptPath)) {
        return;
    }

    bool check = false;
    for (const auto& arg : params.processArgv) {
        if (arg == "--check") {
            check = true;
            break;
        }
    }

    const GeneratedOutputResult result = params.run(check);
    if (!result.changed) {
        return;
    }

    const fs::path relativeOutputPath =
        fs::relative(result.outputPath, fs::current_path());

    if (check) {
        std::cerr << "[" << params.label << "] stale generated output at "
                  << relativeOutputPath.generic_string() << '\n';
        processExitCode = 1;
        return;
    }

    std::cout << "[" << params.label << "] wrote "
              << relativeOutputPath.generic_string() << '\n';
}

} // namespace generated_output_utils
