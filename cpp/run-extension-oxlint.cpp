// abstraction-provenance: {"artifact_sha256": "43ca8189ab2f56c4ee0545182ba8ec4f1893b2b1582d915f320c77301e4c4453", "source_sha256": "12dffdae6f3576ff268694787ca9415cbb1e307cb0b7cb39a0784412c35e1318", "target_language": "cpp"}
// run-extension-oxlint.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/run-extension-oxlint.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <algorithm>
#include <cerrno>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <map>
#include <stdexcept>
#include <string>
#include <string_view>
#include <sys/file.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <fcntl.h>
#include <unistd.h>
#include <variant>
#include <vector>

namespace extension_oxlint {

namespace fs = std::filesystem;

struct Params {
    std::string toolName;
    std::string lockName;
    std::string tempDirPrefix;
    std::string emptyMessage;
    std::vector<std::string> roots;
};

struct JsonValue {
    using Array = std::vector<JsonValue>;
    using Object = std::vector<std::pair<std::string, JsonValue>>;
    using Value = std::variant<std::nullptr_t, bool, std::string, Array, Object>;

    Value value;

    bool isArray() const { return std::holds_alternative<Array>(value); }
    bool isObject() const { return std::holds_alternative<Object>(value); }
    bool isString() const { return std::holds_alternative<std::string>(value); }

    Array& asArray() { return std::get<Array>(value); }
    Object& asObject() { return std::get<Object>(value); }
    const std::string& asString() const { return std::get<std::string>(value); }
};

class JsonParser {
public:
    explicit JsonParser(std::string input) : input_(std::move(input)) {}

    JsonValue parse() {
        skipWhitespace();
        JsonValue result = parseValue();
        skipWhitespace();
        if (position_ != input_.size()) {
            fail("Unexpected trailing data");
        }
        return result;
    }

private:
    std::string input_;
    std::size_t position_ = 0;

    [[noreturn]] void fail(const std::string& message) const {
        throw std::runtime_error("Invalid JSON: " + message);
    }

    void skipWhitespace() {
        while (position_ < input_.size() &&
               (input_[position_] == ' ' || input_[position_] == '\n' ||
                input_[position_] == '\r' || input_[position_] == '\t')) {
            ++position_;
        }
    }

    bool consume(char c) {
        if (position_ < input_.size() && input_[position_] == c) {
            ++position_;
            return true;
        }
        return false;
    }

    JsonValue parseValue() {
        skipWhitespace();
        if (position_ >= input_.size()) {
            fail("Unexpected end of input");
        }

        const char c = input_[position_];
        if (c == '{') return parseObject();
        if (c == '[') return parseArray();
        if (c == '"') return JsonValue{parseString()};
        if (c == 't') return parseLiteral("true", JsonValue{true});
        if (c == 'f') return parseLiteral("false", JsonValue{false});
        if (c == 'n') return parseLiteral("null", JsonValue{nullptr});
        if (c == '-' || (c >= '0' && c <= '9')) return JsonValue{parseNumber()};
        fail("Unexpected token");
    }

    JsonValue parseLiteral(const char* literal, JsonValue value) {
        const std::string_view expected(literal);
        if (input_.compare(position_, expected.size(), expected) != 0) {
            fail("Invalid literal");
        }
        position_ += expected.size();
        return value;
    }

    static void appendUtf8(std::string& out, unsigned int codePoint) {
        if (codePoint <= 0x7f) {
            out.push_back(static_cast<char>(codePoint));
        } else if (codePoint <= 0x7ff) {
            out.push_back(static_cast<char>(0xc0 | (codePoint >> 6)));
            out.push_back(static_cast<char>(0x80 | (codePoint & 0x3f)));
        } else if (codePoint <= 0xffff) {
            out.push_back(static_cast<char>(0xe0 | (codePoint >> 12)));
            out.push_back(static_cast<char>(0x80 | ((codePoint >> 6) & 0x3f)));
            out.push_back(static_cast<char>(0x80 | (codePoint & 0x3f)));
        } else {
            out.push_back(static_cast<char>(0xf0 | (codePoint >> 18)));
            out.push_back(static_cast<char>(0x80 | ((codePoint >> 12) & 0x3f)));
            out.push_back(static_cast<char>(0x80 | ((codePoint >> 6) & 0x3f)));
            out.push_back(static_cast<char>(0x80 | (codePoint & 0x3f)));
        }
    }

    unsigned int parseHex4() {
        if (position_ + 4 > input_.size()) fail("Incomplete Unicode escape");
        unsigned int value = 0;
        for (int i = 0; i < 4; ++i) {
            const char c = input_[position_++];
            value <<= 4;
            if (c >= '0' && c <= '9') value |= static_cast<unsigned int>(c - '0');
            else if (c >= 'a' && c <= 'f') value |= static_cast<unsigned int>(c - 'a' + 10);
            else if (c >= 'A' && c <= 'F') value |= static_cast<unsigned int>(c - 'A' + 10);
            else fail("Invalid Unicode escape");
        }
        return value;
    }

    std::string parseString() {
        if (!consume('"')) fail("Expected string");
        std::string result;
        while (position_ < input_.size()) {
            const unsigned char c = static_cast<unsigned char>(input_[position_++]);
            if (c == '"') return result;
            if (c < 0x20) fail("Unescaped control character");
            if (c != '\\') {
                result.push_back(static_cast<char>(c));
                continue;
            }
            if (position_ >= input_.size()) fail("Incomplete escape");
            const char escaped = input_[position_++];
            switch (escaped) {
                case '"': result.push_back('"'); break;
                case '\\': result.push_back('\\'); break;
                case '/': result.push_back('/'); break;
                case 'b': result.push_back('\b'); break;
                case 'f': result.push_back('\f'); break;
                case 'n': result.push_back('\n'); break;
                case 'r': result.push_back('\r'); break;
                case 't': result.push_back('\t'); break;
                case 'u': {
                    unsigned int codePoint = parseHex4();
                    if (codePoint >= 0xd800 && codePoint <= 0xdbff) {
                        if (position_ + 2 > input_.size() ||
                            input_[position_] != '\\' || input_[position_ + 1] != 'u') {
                            fail("Invalid surrogate pair");
                        }
                        position_ += 2;
                        const unsigned int low = parseHex4();
                        if (low < 0xdc00 || low > 0xdfff) fail("Invalid surrogate pair");
                        codePoint = 0x10000 + ((codePoint - 0xd800) << 10) + (low - 0xdc00);
                    } else if (codePoint >= 0xdc00 && codePoint <= 0xdfff) {
                        fail("Invalid surrogate pair");
                    }
                    appendUtf8(result, codePoint);
                    break;
                }
                default: fail("Invalid escape");
            }
        }
        fail("Unterminated string");
    }

    std::string parseNumber() {
        const std::size_t start = position_;
        consume('-');
        if (consume('0')) {
            if (position_ < input_.size() && input_[position_] >= '0' && input_[position_] <= '9') {
                fail("Leading zero in number");
            }
        } else {
            if (position_ >= input_.size() || input_[position_] < '1' || input_[position_] > '9') {
                fail("Invalid number");
            }
            while (position_ < input_.size() && input_[position_] >= '0' && input_[position_] <= '9') {
                ++position_;
            }
        }

        if (consume('.')) {
            if (position_ >= input_.size() || input_[position_] < '0' || input_[position_] > '9') {
                fail("Invalid fraction");
            }
            while (position_ < input_.size() && input_[position_] >= '0' && input_[position_] <= '9') {
                ++position_;
            }
        }

        if (position_ < input_.size() && (input_[position_] == 'e' || input_[position_] == 'E')) {
            ++position_;
            if (position_ < input_.size() && (input_[position_] == '+' || input_[position_] == '-')) {
                ++position_;
            }
            if (position_ >= input_.size() || input_[position_] < '0' || input_[position_] > '9') {
                fail("Invalid exponent");
            }
            while (position_ < input_.size() && input_[position_] >= '0' && input_[position_] <= '9') {
                ++position_;
            }
        }
        return input_.substr(start, position_ - start);
    }

    JsonValue parseArray() {
        consume('[');
        JsonValue::Array values;
        skipWhitespace();
        if (consume(']')) return JsonValue{std::move(values)};
        while (true) {
            values.push_back(parseValue());
            skipWhitespace();
            if (consume(']')) break;
            if (!consume(',')) fail("Expected ',' or ']'");
            skipWhitespace();
        }
        return JsonValue{std::move(values)};
    }

    JsonValue parseObject() {
        consume('{');
        JsonValue::Object values;
        skipWhitespace();
        if (consume('}')) return JsonValue{std::move(values)};
        while (true) {
            skipWhitespace();
            if (position_ >= input_.size() || input_[position_] != '"') fail("Expected object key");
            std::string key = parseString();
            skipWhitespace();
            if (!consume(':')) fail("Expected ':'");
            JsonValue value = parseValue();

            auto found = std::find_if(values.begin(), values.end(), [&](const auto& item) {
                return item.first == key;
            });
            if (found == values.end()) values.emplace_back(std::move(key), std::move(value));
            else found->second = std::move(value);

            skipWhitespace();
            if (consume('}')) break;
            if (!consume(',')) fail("Expected ',' or '}'");
        }
        return JsonValue{std::move(values)};
    }
};

std::string quoteJson(const std::string& value) {
    std::string result = "\"";
    static const char hex[] = "0123456789abcdef";
    for (unsigned char c : value) {
        switch (c) {
            case '"': result += "\\\""; break;
            case '\\': result += "\\\\"; break;
            case '\b': result += "\\b"; break;
            case '\f': result += "\\f"; break;
            case '\n': result += "\\n"; break;
            case '\r': result += "\\r"; break;
            case '\t': result += "\\t"; break;
            default:
                if (c < 0x20) {
                    result += "\\u00";
                    result.push_back(hex[c >> 4]);
                    result.push_back(hex[c & 0x0f]);
                } else {
                    result.push_back(static_cast<char>(c));
                }
        }
    }
    result.push_back('"');
    return result;
}

std::string stringifyJson(const JsonValue& value, int depth = 0) {
    const std::string indent(static_cast<std::size_t>(depth) * 2, ' ');
    const std::string childIndent(static_cast<std::size_t>(depth + 1) * 2, ' ');

    if (std::holds_alternative<std::nullptr_t>(value.value)) return "null";
    if (const auto* boolean = std::get_if<bool>(&value.value)) return *boolean ? "true" : "false";
    if (const auto* string = std::get_if<std::string>(&value.value)) {
        if (!string->empty() && (std::isdigit(static_cast<unsigned char>((*string)[0])) ||
                                 (*string)[0] == '-')) {
            return *string;
        }
        return quoteJson(*string);
    }
    if (const auto* array = std::get_if<JsonValue::Array>(&value.value)) {
        if (array->empty()) return "[]";
        std::string result = "[\n";
        for (std::size_t i = 0; i < array->size(); ++i) {
            result += childIndent + stringifyJson((*array)[i], depth + 1);
            result += (i + 1 == array->size()) ? "\n" : ",\n";
        }
        return result + indent + "]";
    }
    const auto& object = std::get<JsonValue::Object>(value.value);
    if (object.empty()) return "{}";
    std::string result = "{\n";
    for (std::size_t i = 0; i < object.size(); ++i) {
        result += childIndent + quoteJson(object[i].first) + ": " +
                  stringifyJson(object[i].second, depth + 1);
        result += (i + 1 == object.size()) ? "\n" : ",\n";
    }
    return result + indent + "}";
}

class FileLock {
public:
    explicit FileLock(const fs::path& path) {
        fd_ = ::open(path.c_str(), O_CREAT | O_RDWR, 0600);
        if (fd_ < 0) throw std::runtime_error("Unable to open lock file: " + std::string(std::strerror(errno)));
        if (::flock(fd_, LOCK_EX) != 0) {
            const std::string error = std::strerror(errno);
            ::close(fd_);
            fd_ = -1;
            throw std::runtime_error("Unable to acquire lock: " + error);
        }
    }

    FileLock(const FileLock&) = delete;
    FileLock& operator=(const FileLock&) = delete;

    ~FileLock() {
        if (fd_ >= 0) {
            ::flock(fd_, LOCK_UN);
            ::close(fd_);
        }
    }

private:
    int fd_ = -1;
};

std::string hashString(const std::string& input) {
    unsigned long long hash = 14695981039346656037ull;
    for (unsigned char c : input) {
        hash ^= c;
        hash *= 1099511628211ull;
    }
    static const char digits[] = "0123456789abcdef";
    std::string result(16, '0');
    for (int i = 15; i >= 0; --i) {
        result[static_cast<std::size_t>(i)] = digits[hash & 0xf];
        hash >>= 4;
    }
    return result;
}

fs::path lockPath(const fs::path& cwd, const std::string& lockName) {
    const char* tmp = std::getenv("TMPDIR");
    fs::path temp = (tmp && *tmp) ? fs::path(tmp) : fs::path("/tmp");
    return temp / ("local-heavy-check-" + hashString(cwd.string() + "\n" + lockName) + ".lock");
}

std::map<std::string, std::string> currentEnvironment() {
    std::map<std::string, std::string> result;
    extern char** environ;
    for (char** entry = environ; entry && *entry; ++entry) {
        std::string item(*entry);
        const auto equals = item.find('=');
        if (equals != std::string::npos) {
            result[item.substr(0, equals)] = item.substr(equals + 1);
        }
    }
    return result;
}

struct ProcessResult {
    int status;
};

ProcessResult spawnSync(const std::string& executable,
                        const std::vector<std::string>& args,
                        const fs::path& cwd,
                        const std::map<std::string, std::string>& environment) {
    pid_t pid = ::fork();
    if (pid < 0) {
        throw std::runtime_error("Unable to start process: " + std::string(std::strerror(errno)));
    }

    if (pid == 0) {
        if (!cwd.empty() && ::chdir(cwd.c_str()) != 0) _exit(127);

        ::clearenv();
        for (const auto& [key, value] : environment) {
            ::setenv(key.c_str(), value.c_str(), 1);
        }

        std::vector<std::string> storage;
        storage.reserve(args.size() + 1);
        storage.push_back(executable);
        storage.insert(storage.end(), args.begin(), args.end());

        std::vector<char*> argv;
        argv.reserve(storage.size() + 1);
        for (auto& item : storage) argv.push_back(item.data());
        argv.push_back(nullptr);

        ::execvp(executable.c_str(), argv.data());
        _exit(errno == ENOENT ? 127 : 126);
    }

    int waitStatus = 0;
    while (::waitpid(pid, &waitStatus, 0) < 0) {
        if (errno != EINTR) {
            throw std::runtime_error("Unable to wait for process: " + std::string(std::strerror(errno)));
        }
    }

    if (WIFEXITED(waitStatus)) return {WEXITSTATUS(waitStatus)};
    return {1};
}

std::string findNodeExecutable() {
    const char* pathValue = std::getenv("PATH");
    const std::string path = pathValue ? pathValue : "";
    std::size_t start = 0;
    while (start <= path.size()) {
        const std::size_t end = path.find(':', start);
        const std::string directory = path.substr(start, end == std::string::npos ? end : end - start);
        fs::path candidate = (directory.empty() ? fs::path(".") : fs::path(directory)) / "node";
        if (::access(candidate.c_str(), X_OK) == 0) return candidate.string();
        if (end == std::string::npos) break;
        start = end + 1;
    }
    return "node";
}

void prepareExtensionPackageBoundaryArtifacts(const fs::path& repoRoot) {
    FileLock lock(lockPath(repoRoot, "extension-package-boundary-artifacts"));
    const fs::path script = fs::absolute(repoRoot / "scripts" /
                                         "prepare-extension-package-boundary-artifacts.mjs");
    const auto result = spawnSync(findNodeExecutable(), {script.string()}, repoRoot, currentEnvironment());
    if (result.status != 0) {
        // Entspricht dem Setzen von process.exitCode; der abschliessende Oxlint-Status
        // bestimmt im aufrufenden Code den endgültigen Rückgabewert.
    }
}

bool isTopLevelExtensionsIgnorePattern(const std::string& pattern) {
    std::string normalized = pattern;
    const auto first = normalized.find_first_not_of(" \t\n\r\f\v");
    if (first == std::string::npos) normalized.clear();
    else {
        const auto last = normalized.find_last_not_of(" \t\n\r\f\v");
        normalized = normalized.substr(first, last - first + 1);
    }

    std::replace(normalized.begin(), normalized.end(), '\\', '/');
    while (normalized.rfind("./", 0) == 0) normalized.erase(0, 2);
    while (normalized.rfind("/", 0) == 0) normalized.erase(0, 1);

    return normalized == "extensions" || normalized == "extensions/" ||
           normalized == "extensions/**";
}

void writeTempOxlintConfig(const fs::path& repoRoot, const fs::path& configPath) {
    const fs::path sourcePath = fs::absolute(repoRoot / ".oxlintrc.json");
    std::ifstream input(sourcePath, std::ios::binary);
    if (!input) throw std::runtime_error("Unable to read " + sourcePath.string());

    std::string content((std::istreambuf_iterator<char>(input)), std::istreambuf_iterator<char>());
    JsonValue config = JsonParser(std::move(content)).parse();
    if (!config.isObject()) throw std::runtime_error(".oxlintrc.json must contain a JSON object");

    auto& properties = config.asObject();
    properties.erase(std::remove_if(properties.begin(), properties.end(), [](const auto& property) {
        return property.first == "$schema";
    }), properties.end());

    for (const auto& property : properties) {
        if (property.first != "ignorePatterns" || !property.second.isArray()) continue;
        for (const auto& pattern : property.second.asArray()) {
            if (!pattern.isString()) {
                throw std::runtime_error("ignorePatterns entries must be strings");
            }
            if (isTopLevelExtensionsIgnorePattern(pattern.asString())) {
                throw std::runtime_error(
                    "Refusing to run extension oxlint with .oxlintrc.json ignore pattern " +
                    quoteJson(pattern.asString()) +
                    ". Remove the top-level extensions ignore so root and focused lint agree.");
            }
        }
    }

    std::ofstream output(configPath, std::ios::binary);
    if (!output) throw std::runtime_error("Unable to write temporary oxlint config");
    output << stringifyJson(config) << '\n';
    if (!output) throw std::runtime_error("Unable to write temporary oxlint config");
}

void collectTypeScriptFiles(const fs::path& directoryPath,
                            const fs::path& repoRoot,
                            std::vector<std::string>& files) {
    std::vector<fs::directory_entry> entries;
    for (const auto& entry : fs::directory_iterator(directoryPath)) {
        entries.push_back(entry);
    }
    std::sort(entries.begin(), entries.end(), [](const auto& left, const auto& right) {
        return left.path().filename().string() < right.path().filename().string();
    });

    for (const auto& entry : entries) {
        const fs::file_status status = entry.symlink_status();
        if (fs::is_directory(status)) {
            collectTypeScriptFiles(entry.path(), repoRoot, files);
            continue;
        }
        if (!fs::is_regular_file(status)) continue;

        const std::string name = entry.path().filename().string();
        if (name.size() < 3 ||
            (name.compare(name.size() - 3, 3, ".ts") != 0 &&
             (name.size() < 4 || name.compare(name.size() - 4, 4, ".tsx") != 0))) {
            continue;
        }

        fs::path relative = entry.path().lexically_relative(repoRoot);
        std::string normalized = relative.generic_string();
        files.push_back(std::move(normalized));
    }
}

int runExtensionOxlint(const Params& params, int argc, char* argv[]) {
    const fs::path repoRoot = fs::current_path();
    const fs::path oxlintPath = fs::absolute("node_modules/.bin/oxlint");

    FileLock releaseLock(lockPath(repoRoot, params.lockName));

    const char* tmpValue = std::getenv("TMPDIR");
    const fs::path systemTemp = (tmpValue && *tmpValue) ? fs::path(tmpValue) : fs::path("/tmp");
    std::string tempTemplate = (systemTemp / (params.tempDirPrefix + "XXXXXX")).string();
    std::vector<char> tempBuffer(tempTemplate.begin(), tempTemplate.end());
    tempBuffer.push_back('\0');

    char* createdTemp = ::mkdtemp(tempBuffer.data());
    if (!createdTemp) {
        throw std::runtime_error("Unable to create temporary directory: " +
                                 std::string(std::strerror(errno)));
    }
    const fs::path tempDir(createdTemp);
    const fs::path tempConfigPath = tempDir / "oxlint.json";

    try {
        prepareExtensionPackageBoundaryArtifacts(repoRoot);

        std::vector<std::string> extensionFiles;
        for (const auto& root : params.roots) {
            collectTypeScriptFiles(fs::absolute(repoRoot / root), repoRoot, extensionFiles);
        }

        if (extensionFiles.empty()) {
            std::cerr << params.emptyMessage << '\n';
            std::exit(1);
        }

        writeTempOxlintConfig(repoRoot, tempConfigPath);

        std::vector<std::string> args = {"-c", tempConfigPath.string()};
        for (int i = 1; i < argc; ++i) args.emplace_back(argv[i]);
        args.insert(args.end(), extensionFiles.begin(), extensionFiles.end());

        // applyLocalOxlintPolicy erhält hier unveränderte Argumente und die
        // aktuelle Umgebung, da dessen Implementierung nicht Teil der Quelldatei ist.
        const auto result = spawnSync(oxlintPath.string(), args, repoRoot, currentEnvironment());

        std::error_code ignored;
        fs::remove_all(tempDir, ignored);
        return result.status;
    } catch (...) {
        std::error_code ignored;
        fs::remove_all(tempDir, ignored);
        throw;
    }
}

} // namespace extension_oxlint
