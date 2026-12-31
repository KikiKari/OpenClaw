// abstraction-provenance: {"artifact_sha256": "2aa50d5a7ac443656d09303fdc0c63d2ea40e94ded87bf34bfc610c6c58ab6ef", "source_sha256": "f198925e5c21dc828628def1707ba79512014dafa5a425580bbf80881a4b0ed7", "target_language": "cpp"}
// ghsa-patch.mjs — portiert nach cpp
// Quelle: javascript, Manager: ghsa-patch.mjs
// Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

#include <algorithm>
#include <cerrno>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <map>
#include <random>
#include <regex>
#include <string>
#include <thread>
#include <variant>
#include <vector>

#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

struct JsonValue {
    using Array = std::vector<JsonValue>;
    using Object = std::vector<std::pair<std::string, JsonValue>>;
    struct Number {
        std::string text;
    };

    std::variant<std::nullptr_t, bool, Number, std::string, Array, Object> value;

    JsonValue() : value(nullptr) {}
    JsonValue(std::nullptr_t) : value(nullptr) {}
    JsonValue(bool v) : value(v) {}
    JsonValue(Number v) : value(std::move(v)) {}
    JsonValue(std::string v) : value(std::move(v)) {}
    JsonValue(const char* v) : value(std::string(v)) {}
    JsonValue(Array v) : value(std::move(v)) {}
    JsonValue(Object v) : value(std::move(v)) {}

    const JsonValue* get(const std::string& key) const {
        const auto* object = std::get_if<Object>(&value);
        if (!object) return nullptr;
        for (const auto& item : *object) {
            if (item.first == key) return &item.second;
        }
        return nullptr;
    }
};

class JsonParser {
public:
    explicit JsonParser(const std::string& input) : input_(input) {}

    JsonValue parse() {
        skipWhitespace();
        JsonValue result = parseValue();
        skipWhitespace();
        if (position_ != input_.size()) throw std::runtime_error("Unexpected trailing JSON data");
        return result;
    }

private:
    const std::string& input_;
    std::size_t position_ = 0;

    void skipWhitespace() {
        while (position_ < input_.size() &&
               (input_[position_] == ' ' || input_[position_] == '\t' ||
                input_[position_] == '\n' || input_[position_] == '\r')) {
            ++position_;
        }
    }

    char take() {
        if (position_ >= input_.size()) throw std::runtime_error("Unexpected end of JSON");
        return input_[position_++];
    }

    bool consume(const std::string& text) {
        if (input_.compare(position_, text.size(), text) == 0) {
            position_ += text.size();
            return true;
        }
        return false;
    }

    JsonValue parseValue() {
        skipWhitespace();
        if (position_ >= input_.size()) throw std::runtime_error("Unexpected end of JSON");

        const char c = input_[position_];
        if (c == '"') return JsonValue(parseString());
        if (c == '{') return parseObject();
        if (c == '[') return parseArray();
        if (c == 't' && consume("true")) return JsonValue(true);
        if (c == 'f' && consume("false")) return JsonValue(false);
        if (c == 'n' && consume("null")) return JsonValue(nullptr);
        if (c == '-' || (c >= '0' && c <= '9')) return JsonValue(JsonValue::Number{parseNumber()});
        throw std::runtime_error("Invalid JSON value");
    }

    static void appendUtf8(std::string& out, unsigned int codepoint) {
        if (codepoint <= 0x7F) {
            out.push_back(static_cast<char>(codepoint));
        } else if (codepoint <= 0x7FF) {
            out.push_back(static_cast<char>(0xC0 | (codepoint >> 6)));
            out.push_back(static_cast<char>(0x80 | (codepoint & 0x3F)));
        } else if (codepoint <= 0xFFFF) {
            out.push_back(static_cast<char>(0xE0 | (codepoint >> 12)));
            out.push_back(static_cast<char>(0x80 | ((codepoint >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (codepoint & 0x3F)));
        } else {
            out.push_back(static_cast<char>(0xF0 | (codepoint >> 18)));
            out.push_back(static_cast<char>(0x80 | ((codepoint >> 12) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | ((codepoint >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (codepoint & 0x3F)));
        }
    }

    unsigned int parseHex4() {
        unsigned int result = 0;
        for (int i = 0; i < 4; ++i) {
            const char c = take();
            result <<= 4;
            if (c >= '0' && c <= '9') result |= static_cast<unsigned int>(c - '0');
            else if (c >= 'a' && c <= 'f') result |= static_cast<unsigned int>(c - 'a' + 10);
            else if (c >= 'A' && c <= 'F') result |= static_cast<unsigned int>(c - 'A' + 10);
            else throw std::runtime_error("Invalid JSON Unicode escape");
        }
        return result;
    }

    std::string parseString() {
        if (take() != '"') throw std::runtime_error("Expected JSON string");
        std::string result;
        while (true) {
            const char c = take();
            if (c == '"') break;
            if (static_cast<unsigned char>(c) < 0x20) throw std::runtime_error("Invalid JSON string");
            if (c != '\\') {
                result.push_back(c);
                continue;
            }
            const char escaped = take();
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
                    unsigned int codepoint = parseHex4();
                    if (codepoint >= 0xD800 && codepoint <= 0xDBFF) {
                        if (take() != '\\' || take() != 'u') throw std::runtime_error("Invalid JSON surrogate pair");
                        const unsigned int low = parseHex4();
                        if (low < 0xDC00 || low > 0xDFFF) throw std::runtime_error("Invalid JSON surrogate pair");
                        codepoint = 0x10000 + ((codepoint - 0xD800) << 10) + (low - 0xDC00);
                    } else if (codepoint >= 0xDC00 && codepoint <= 0xDFFF) {
                        throw std::runtime_error("Invalid JSON surrogate pair");
                    }
                    appendUtf8(result, codepoint);
                    break;
                }
                default: throw std::runtime_error("Invalid JSON escape");
            }
        }
        return result;
    }

    std::string parseNumber() {
        const std::size_t start = position_;
        if (input_[position_] == '-') ++position_;
        if (position_ >= input_.size()) throw std::runtime_error("Invalid JSON number");
        if (input_[position_] == '0') {
            ++position_;
        } else {
            if (input_[position_] < '1' || input_[position_] > '9') throw std::runtime_error("Invalid JSON number");
            while (position_ < input_.size() && input_[position_] >= '0' && input_[position_] <= '9') ++position_;
        }
        if (position_ < input_.size() && input_[position_] == '.') {
            ++position_;
            const std::size_t fractionStart = position_;
            while (position_ < input_.size() && input_[position_] >= '0' && input_[position_] <= '9') ++position_;
            if (fractionStart == position_) throw std::runtime_error("Invalid JSON number");
        }
        if (position_ < input_.size() && (input_[position_] == 'e' || input_[position_] == 'E')) {
            ++position_;
            if (position_ < input_.size() && (input_[position_] == '+' || input_[position_] == '-')) ++position_;
            const std::size_t exponentStart = position_;
            while (position_ < input_.size() && input_[position_] >= '0' && input_[position_] <= '9') ++position_;
            if (exponentStart == position_) throw std::runtime_error("Invalid JSON number");
        }
        return input_.substr(start, position_ - start);
    }

    JsonValue parseArray() {
        take();
        skipWhitespace();
        JsonValue::Array result;
        if (position_ < input_.size() && input_[position_] == ']') {
            ++position_;
            return JsonValue(std::move(result));
        }
        while (true) {
            result.push_back(parseValue());
            skipWhitespace();
            const char c = take();
            if (c == ']') break;
            if (c != ',') throw std::runtime_error("Expected comma in JSON array");
            skipWhitespace();
        }
        return JsonValue(std::move(result));
    }

    JsonValue parseObject() {
        take();
        skipWhitespace();
        JsonValue::Object result;
        if (position_ < input_.size() && input_[position_] == '}') {
            ++position_;
            return JsonValue(std::move(result));
        }
        while (true) {
            if (position_ >= input_.size() || input_[position_] != '"') throw std::runtime_error("Expected JSON object key");
            std::string key = parseString();
            skipWhitespace();
            if (take() != ':') throw std::runtime_error("Expected colon in JSON object");
            result.emplace_back(std::move(key), parseValue());
            skipWhitespace();
            const char c = take();
            if (c == '}') break;
            if (c != ',') throw std::runtime_error("Expected comma in JSON object");
            skipWhitespace();
        }
        return JsonValue(std::move(result));
    }
};

static std::string escapeJsonString(const std::string& value) {
    std::string result = "\"";
    static const char* hex = "0123456789abcdef";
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
                    result.push_back(hex[c & 0x0F]);
                } else {
                    result.push_back(static_cast<char>(c));
                }
        }
    }
    result.push_back('"');
    return result;
}

static std::string stringifyJson(const JsonValue& value, int indent = 0, int depth = 0) {
    if (std::holds_alternative<std::nullptr_t>(value.value)) return "null";
    if (const auto* boolean = std::get_if<bool>(&value.value)) return *boolean ? "true" : "false";
    if (const auto* number = std::get_if<JsonValue::Number>(&value.value)) return number->text;
    if (const auto* string = std::get_if<std::string>(&value.value)) return escapeJsonString(*string);

    const std::string pad(static_cast<std::size_t>(depth * indent), ' ');
    const std::string childPad(static_cast<std::size_t>((depth + 1) * indent), ' ');
    if (const auto* array = std::get_if<JsonValue::Array>(&value.value)) {
        if (array->empty()) return "[]";
        std::string result = "[\n";
        for (std::size_t i = 0; i < array->size(); ++i) {
            result += childPad + stringifyJson((*array)[i], indent, depth + 1);
            if (i + 1 != array->size()) result += ',';
            result += '\n';
        }
        return result + pad + ']';
    }

    const auto& object = std::get<JsonValue::Object>(value.value);
    if (object.empty()) return "{}";
    std::string result = "{\n";
    for (std::size_t i = 0; i < object.size(); ++i) {
        result += childPad + escapeJsonString(object[i].first) + (indent ? ": " : ":");
        result += stringifyJson(object[i].second, indent, depth + 1);
        if (i + 1 != object.size()) result += ',';
        result += '\n';
    }
    return result + pad + '}';
}

struct ProcessResult {
    int status = -1;
    std::string stdoutText;
    std::string stderrText;
};

static void readPipe(int fd, std::string& output) {
    char buffer[8192];
    while (true) {
        const ssize_t count = read(fd, buffer, sizeof(buffer));
        if (count > 0) output.append(buffer, static_cast<std::size_t>(count));
        else if (count < 0 && errno == EINTR) continue;
        else break;
    }
    close(fd);
}

static ProcessResult runProcess(const std::vector<std::string>& args) {
    int outPipe[2];
    int errPipe[2];
    if (pipe(outPipe) != 0 || pipe(errPipe) != 0) {
        throw std::runtime_error("Could not create process pipes");
    }

    const pid_t pid = fork();
    if (pid < 0) throw std::runtime_error("Could not create child process");
    if (pid == 0) {
        dup2(outPipe[1], STDOUT_FILENO);
        dup2(errPipe[1], STDERR_FILENO);
        close(outPipe[0]);
        close(outPipe[1]);
        close(errPipe[0]);
        close(errPipe[1]);

        std::vector<char*> argv;
        argv.reserve(args.size() + 1);
        for (const auto& arg : args) argv.push_back(const_cast<char*>(arg.c_str()));
        argv.push_back(nullptr);
        execvp(argv[0], argv.data());
        const std::string error = std::string("Could not execute ") + args[0] + ": " + std::strerror(errno) + "\n";
        write(STDERR_FILENO, error.data(), error.size());
        _exit(127);
    }

    close(outPipe[1]);
    close(errPipe[1]);
    ProcessResult result;
    std::thread outReader(readPipe, outPipe[0], std::ref(result.stdoutText));
    std::thread errReader(readPipe, errPipe[0], std::ref(result.stderrText));

    int waitStatus = 0;
    while (waitpid(pid, &waitStatus, 0) < 0 && errno == EINTR) {}
    outReader.join();
    errReader.join();

    if (WIFEXITED(waitStatus)) result.status = WEXITSTATUS(waitStatus);
    else if (WIFSIGNALED(waitStatus)) result.status = 128 + WTERMSIG(waitStatus);
    return result;
}

[[noreturn]] static void fail(const std::string& message) {
    std::cerr << message << '\n';
    std::exit(1);
}

static std::string trim(const std::string& value) {
    const std::string whitespace = " \t\n\r\f\v";
    const std::size_t start = value.find_first_not_of(whitespace);
    if (start == std::string::npos) return "";
    const std::size_t end = value.find_last_not_of(whitespace);
    return value.substr(start, end - start + 1);
}

static std::string joinArgs(const std::vector<std::string>& args) {
    std::string result;
    for (std::size_t i = 0; i < args.size(); ++i) {
        if (i) result += ' ';
        result += args[i];
    }
    return result;
}

static std::string runGh(const std::vector<std::string>& args) {
    std::vector<std::string> command;
    command.push_back("gh");
    command.insert(command.end(), args.begin(), args.end());
    const ProcessResult proc = runProcess(command);
    if (proc.status != 0) {
        const std::string error = trim(proc.stderrText);
        const std::string output = trim(proc.stdoutText);
        fail(!error.empty() ? error : (!output.empty() ? output : "gh " + joinArgs(args) + " failed"));
    }
    return proc.stdoutText;
}

static std::string deriveRepoFromOrigin() {
    const ProcessResult proc = runProcess({"git", "remote", "get-url", "origin"});
    if (proc.status != 0) {
        const std::string error = trim(proc.stderrText);
        fail(!error.empty() ? error : trim(proc.stdoutText));
    }
    const std::string remote = trim(proc.stdoutText);
    const std::regex pattern(R"(github\.com[/:]([^/]+)/([^/.]+)(?:\.git)?$)", std::regex::icase);
    std::smatch match;
    if (!std::regex_search(remote, match, pattern)) {
        fail("Could not parse origin remote: " + remote);
    }
    return match[1].str() + "/" + match[2].str();
}

static std::string parseGhsaId(const std::string& value) {
    const std::regex pattern(R"(GHSA-[a-z0-9]{4}-[a-z0-9]{4}-[a-z0-9]{4})", std::regex::icase);
    std::smatch match;
    if (!std::regex_search(value, match, pattern)) {
        fail("Could not parse GHSA id from: " + value);
    }
    return match[0].str();
}

static std::string makeUuid() {
    std::random_device device;
    std::mt19937_64 generator(device());
    unsigned char bytes[16];
    for (int i = 0; i < 16; i += 8) {
        const std::uint64_t value = generator();
        for (int j = 0; j < 8; ++j) bytes[i + j] = static_cast<unsigned char>(value >> (j * 8));
    }
    bytes[6] = static_cast<unsigned char>((bytes[6] & 0x0F) | 0x40);
    bytes[8] = static_cast<unsigned char>((bytes[8] & 0x3F) | 0x80);

    static const char* hex = "0123456789abcdef";
    std::string result;
    for (int i = 0; i < 16; ++i) {
        if (i == 4 || i == 6 || i == 8 || i == 10) result.push_back('-');
        result.push_back(hex[bytes[i] >> 4]);
        result.push_back(hex[bytes[i] & 0x0F]);
    }
    return result;
}

static std::string writeTempJson(const JsonValue& data) {
    const std::filesystem::path file =
        std::filesystem::temp_directory_path() / ("ghsa-patch-" + makeUuid() + ".json");
    std::ofstream output(file, std::ios::binary);
    if (!output) fail("Could not write temporary JSON file: " + file.string());
    output << stringifyJson(data, 2) << '\n';
    if (!output) fail("Could not write temporary JSON file: " + file.string());
    return file.string();
}

static bool jsTruthy(const JsonValue* value) {
    if (!value || std::holds_alternative<std::nullptr_t>(value->value)) return false;
    if (const auto* boolean = std::get_if<bool>(&value->value)) return *boolean;
    if (const auto* string = std::get_if<std::string>(&value->value)) return !string->empty();
    if (const auto* number = std::get_if<JsonValue::Number>(&value->value)) {
        try {
            return std::stod(number->text) != 0.0;
        } catch (...) {
            return true;
        }
    }
    return true;
}

static std::string jsString(const JsonValue& value) {
    if (std::holds_alternative<std::nullptr_t>(value.value)) return "null";
    if (const auto* string = std::get_if<std::string>(&value.value)) return *string;
    if (const auto* boolean = std::get_if<bool>(&value.value)) return *boolean ? "true" : "false";
    if (const auto* number = std::get_if<JsonValue::Number>(&value.value)) return number->text;
    if (std::holds_alternative<JsonValue::Array>(value.value)) return "";
    return "[object Object]";
}

static void usage() {
    std::cerr
        << "Usage:\n"
        << "  node scripts/ghsa-patch.mjs --ghsa <GHSA-id-or-url> [--repo owner/name]\n"
        << "    --summary <text> --severity <low|medium|high|critical>\n"
        << "    --description-file <path>\n"
        << "    --vulnerable-version-range <range>\n"
        << "    --patched-versions <range-or-null>\n"
        << "    [--package openclaw] [--ecosystem npm] [--cvss <vector>]\n";
}

int main(int argc, char* argv[]) {
    std::map<std::string, std::string> args;
    for (int i = 1; i < argc; ++i) {
        const std::string arg = argv[i];
        if (arg.rfind("--", 0) != 0) fail("Unexpected argument: " + arg);
        const std::string key = arg.substr(2);
        if (i + 1 >= argc || std::string(argv[i + 1]).rfind("--", 0) == 0) {
            fail("Missing value for --" + key);
        }
        args[key] = argv[++i];
    }

    if (args["ghsa"].empty() || args["summary"].empty() ||
        args["severity"].empty() || args["description-file"].empty()) {
        usage();
        return 1;
    }

    const std::string repo = args["repo"].empty() ? deriveRepoFromOrigin() : args["repo"];
    const std::string ghsaId = parseGhsaId(args["ghsa"]);
    const std::string advisoryPath = "/repos/" + repo + "/security-advisories/" + ghsaId;

    std::filesystem::path descriptionPath = std::filesystem::absolute(args["description-file"]).lexically_normal();
    if (!std::filesystem::exists(descriptionPath)) {
        fail("Description file does not exist: " + descriptionPath.string());
    }

    const std::string currentText = runGh({
        "api", "-H", "X-GitHub-Api-Version: 2022-11-28", advisoryPath
    });
    const JsonValue current = JsonParser(currentText).parse();

    const auto cvssArg = args.find("cvss");
    const JsonValue* currentCvss = current.get("cvss");
    const JsonValue* currentVector = currentCvss ? currentCvss->get("vector_string") : nullptr;
    const bool hasRestoredCvss = cvssArg != args.end() || jsTruthy(currentVector);
    const std::string restoredCvss = cvssArg != args.end()
        ? cvssArg->second
        : (currentVector ? jsString(*currentVector) : "");

    const std::string ecosystem =
        args.find("ecosystem") != args.end() ? args["ecosystem"] : "npm";
    const std::string packageName =
        args.find("package") != args.end() ? args["package"] : "openclaw";

    const auto vulnerableIt = args.find("vulnerable-version-range");
    const std::string vulnerableRange =
        vulnerableIt == args.end() ? "" : vulnerableIt->second;
    const auto patchedIt = args.find("patched-versions");

    if (vulnerableRange.empty()) fail("Missing --vulnerable-version-range");
    if (patchedIt == args.end()) fail("Missing --patched-versions");

    JsonValue patchedVersions = patchedIt->second == "null"
        ? JsonValue(nullptr)
        : JsonValue(patchedIt->second);

    std::ifstream descriptionInput(descriptionPath, std::ios::binary);
    if (!descriptionInput) fail("Could not read description file: " + descriptionPath.string());
    const std::string description(
        (std::istreambuf_iterator<char>(descriptionInput)),
        std::istreambuf_iterator<char>());

    JsonValue payload(JsonValue::Object{
        {"summary", JsonValue(args["summary"])},
        {"severity", JsonValue(args["severity"])},
        {"description", JsonValue(description)},
        {"vulnerabilities", JsonValue(JsonValue::Array{
            JsonValue(JsonValue::Object{
                {"package", JsonValue(JsonValue::Object{
                    {"ecosystem", JsonValue(ecosystem)},
                    {"name", JsonValue(packageName)}
                })},
                {"vulnerable_version_range", JsonValue(vulnerableRange)},
                {"patched_versions", std::move(patchedVersions)},
                {"vulnerable_functions", JsonValue(JsonValue::Array{})}
            })
        })}
    });

    const std::string patchFile = writeTempJson(payload);
    runGh({
        "api",
        "-H", "X-GitHub-Api-Version: 2022-11-28",
        "-X", "PATCH",
        advisoryPath,
        "--input",
        patchFile
    });

    if (hasRestoredCvss) {
        runGh({
            "api",
            "-H", "X-GitHub-Api-Version: 2022-11-28",
            "-X", "PATCH",
            advisoryPath,
            "-f",
            "cvss_vector_string=" + restoredCvss
        });
    }

    const JsonValue refreshed = JsonParser(runGh({
        "api", "-H", "X-GitHub-Api-Version: 2022-11-28", advisoryPath
    })).parse();

    JsonValue::Object output;
    for (const std::string key : {
             "html_url", "state", "severity", "summary", "vulnerabilities", "cvss", "updated_at"}) {
        const JsonValue* field = refreshed.get(key);
        if (field) output.emplace_back(key, *field);
    }
    std::cout << stringifyJson(JsonValue(std::move(output)), 2) << '\n';
    return 0;
}
