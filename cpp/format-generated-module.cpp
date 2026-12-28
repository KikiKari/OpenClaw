// abstraction-provenance: {"artifact_sha256": "6f7417fec6663f8b02abaf76d28e119e08907c91d056f63f0d3b14df622caffa", "source_sha256": "5826d57477404d40d10bccd3a144f22f3f46ce4897073fa71d1d3868edfe8719", "target_language": "cpp"}
// format-generated-module.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/format-generated-module.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <cerrno>
#include <chrono>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <random>
#include <stdexcept>
#include <string>
#include <system_error>

#ifndef _WIN32
#include <sys/wait.h>
#endif

namespace generated_format {

namespace fs = std::filesystem;

class TemporaryDirectory {
public:
    explicit TemporaryDirectory(const fs::path& parent) {
        std::random_device random;
        for (int attempt = 0; attempt < 100; ++attempt) {
            const auto ticks = std::chrono::steady_clock::now().time_since_epoch().count();
            const auto suffix = std::to_string(ticks) + "-" + std::to_string(random());
            path_ = parent / ("openclaw-generated-format-" + suffix);
            std::error_code error;
            if (fs::create_directory(path_, error)) {
                return;
            }
        }
        throw std::runtime_error("unable to create temporary directory");
    }

    ~TemporaryDirectory() {
        std::error_code error;
        fs::remove_all(path_, error);
    }

    const fs::path& path() const {
        return path_;
    }

private:
    fs::path path_;
};

static std::string quoteArgument(const std::string& value) {
#ifdef _WIN32
    std::string result = "\"";
    for (char character : value) {
        if (character == '"') {
            result += "\\\"";
        } else {
            result += character;
        }
    }
    result += '"';
    return result;
#else
    std::string result = "'";
    for (char character : value) {
        if (character == '\'') {
            result += "'\\''";
        } else {
            result += character;
        }
    }
    result += '\'';
    return result;
#endif
}

static std::string trim(const std::string& value) {
    const std::string whitespace = " \t\n\r\f\v";
    const auto first = value.find_first_not_of(whitespace);
    if (first == std::string::npos) {
        return "";
    }
    const auto last = value.find_last_not_of(whitespace);
    return value.substr(first, last - first + 1);
}

static std::string readFile(const fs::path& path) {
    std::ifstream file(path, std::ios::binary);
    if (!file) {
        throw std::runtime_error("unable to read formatter output");
    }
    return std::string(std::istreambuf_iterator<char>(file), std::istreambuf_iterator<char>());
}

std::string formatGeneratedModule(
    const std::string& source,
    const fs::path& repoRoot,
    const fs::path& outputPath,
    const std::string& errorLabel
) {
    const fs::path resolvedRepoRoot = fs::absolute(repoRoot).lexically_normal();
    const fs::path resolvedOutputPath =
        (outputPath.is_absolute() ? outputPath : resolvedRepoRoot / outputPath).lexically_normal();

    const fs::path directFormatterPath =
        resolvedRepoRoot / "node_modules" / ".bin" / "oxfmt";

#ifdef _WIN32
    const bool useDirectFormatter = false;
#else
    const bool useDirectFormatter = fs::exists(directFormatterPath);
#endif

    const TemporaryDirectory temporaryDirectory(fs::temp_directory_path());
    const fs::path temporaryOutputPath =
        temporaryDirectory.path() / resolvedOutputPath.filename();
    const fs::path stdoutPath = temporaryDirectory.path() / "formatter-stdout.txt";
    const fs::path stderrPath = temporaryDirectory.path() / "formatter-stderr.txt";

    {
        std::ofstream output(temporaryOutputPath, std::ios::binary);
        if (!output) {
            throw std::runtime_error("unable to write temporary formatter input");
        }
        output.write(source.data(), static_cast<std::streamsize>(source.size()));
        if (!output) {
            throw std::runtime_error("unable to write temporary formatter input");
        }
    }

    std::string command;
    if (useDirectFormatter) {
        command = quoteArgument(directFormatterPath.string()) +
                  " --write " + quoteArgument(temporaryOutputPath.string());
    } else {
        command = "pnpm exec oxfmt --write " +
                  quoteArgument(temporaryOutputPath.string());
    }
    command += " > " + quoteArgument(stdoutPath.string()) +
               " 2> " + quoteArgument(stderrPath.string());

    errno = 0;
    const int rawStatus = std::system(command.c_str());
    const int launchError = errno;

    int exitStatus = rawStatus;
    bool processFailedToStart = rawStatus == -1;
#ifndef _WIN32
    if (rawStatus != -1) {
        if (WIFEXITED(rawStatus)) {
            exitStatus = WEXITSTATUS(rawStatus);
        } else if (WIFSIGNALED(rawStatus)) {
            exitStatus = 128 + WTERMSIG(rawStatus);
        } else {
            exitStatus = 1;
        }
    }
#endif

    if (processFailedToStart || exitStatus != 0) {
        std::string standardError;
        std::string standardOutput;
        try {
            standardError = trim(readFile(stderrPath));
        } catch (...) {
        }
        try {
            standardOutput = trim(readFile(stdoutPath));
        } catch (...) {
        }

        std::string details;
        if (!standardError.empty()) {
            details = standardError;
        } else if (!standardOutput.empty()) {
            details = standardOutput;
        } else if (processFailedToStart) {
            details = std::error_code(launchError, std::generic_category()).message();
        } else {
            details = "unknown formatter failure";
        }

        throw std::runtime_error(
            "failed to format generated " + errorLabel + ": " + details
        );
    }

    return readFile(temporaryOutputPath);
}

}  // namespace generated_format
