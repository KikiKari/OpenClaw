// abstraction-provenance: {"artifact_sha256": "156b6e8d5dfc0e26850e83f25bd1c1ecdd1a18c858ed982f979d4e11584a7bbe", "source_sha256": "346410da3c81dbcb8b9af0c9eb9c7f689cacedfa73123affe743e6334789d4ed", "target_language": "cpp"}
// check_nodes.py — portiert nach cpp
// Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/check_nodes.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <algorithm>
#include <cerrno>
#include <chrono>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <fcntl.h>
#include <iomanip>
#include <iostream>
#include <map>
#include <poll.h>
#include <sstream>
#include <string>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#include <utility>
#include <variant>
#include <vector>

struct Json {
    using Array = std::vector<Json>;
    using Object = std::vector<std::pair<std::string, Json>>;
    std::variant<std::nullptr_t, bool, double, std::string, Array, Object> value;

    Json() : value(nullptr) {}
    Json(std::nullptr_t) : value(nullptr) {}
    Json(bool v) : value(v) {}
    Json(int v) : value(static_cast<double>(v)) {}
    Json(double v) : value(v) {}
    Json(const char* v) : value(std::string(v)) {}
    Json(std::string v) : value(std::move(v)) {}
    Json(Array v) : value(std::move(v)) {}
    Json(Object v) : value(std::move(v)) {}

    bool isObject() const { return std::holds_alternative<Object>(value); }
    bool isArray() const { return std::holds_alternative<Array>(value); }
    bool isString() const { return std::holds_alternative<std::string>(value); }
    bool isBool() const { return std::holds_alternative<bool>(value); }

    const Json* get(const std::string& key) const {
        if (!isObject()) return nullptr;
        for (const auto& entry : std::get<Object>(value)) {
            if (entry.first == key) return &entry.second;
        }
        return nullptr;
    }
};

static void appendUtf8(std::string& out, unsigned int cp) {
    if (cp <= 0x7f) {
        out.push_back(static_cast<char>(cp));
    } else if (cp <= 0x7ff) {
        out.push_back(static_cast<char>(0xc0 | (cp >> 6)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3f)));
    } else if (cp <= 0xffff) {
        out.push_back(static_cast<char>(0xe0 | (cp >> 12)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3f)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3f)));
    } else {
        out.push_back(static_cast<char>(0xf0 | (cp >> 18)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3f)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3f)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3f)));
    }
}

class JsonParser {
public:
    explicit JsonParser(const std::string& text) : text_(text), pos_(0) {}

    Json parse() {
        skipWhitespace();
        Json result = parseValue();
        skipWhitespace();
        if (pos_ != text_.size()) throw std::runtime_error("Unexpected trailing data");
        return result;
    }

private:
    const std::string& text_;
    std::size_t pos_;

    void skipWhitespace() {
        while (pos_ < text_.size() &&
               (text_[pos_] == ' ' || text_[pos_] == '\n' ||
                text_[pos_] == '\r' || text_[pos_] == '\t')) {
            ++pos_;
        }
    }

    char take() {
        if (pos_ >= text_.size()) throw std::runtime_error("Unexpected end of JSON");
        return text_[pos_++];
    }

    bool consume(const std::string& token) {
        if (text_.compare(pos_, token.size(), token) == 0) {
            pos_ += token.size();
            return true;
        }
        return false;
    }

    unsigned int parseHex4() {
        if (pos_ + 4 > text_.size()) throw std::runtime_error("Invalid Unicode escape");
        unsigned int value = 0;
        for (int i = 0; i < 4; ++i) {
            char c = text_[pos_++];
            value <<= 4;
            if (c >= '0' && c <= '9') value |= static_cast<unsigned int>(c - '0');
            else if (c >= 'a' && c <= 'f') value |= static_cast<unsigned int>(c - 'a' + 10);
            else if (c >= 'A' && c <= 'F') value |= static_cast<unsigned int>(c - 'A' + 10);
            else throw std::runtime_error("Invalid Unicode escape");
        }
        return value;
    }

    std::string parseString() {
        if (take() != '"') throw std::runtime_error("Expected string");
        std::string result;
        while (pos_ < text_.size()) {
            char c = take();
            if (c == '"') return result;
            if (static_cast<unsigned char>(c) < 0x20) throw std::runtime_error("Control character in string");
            if (c != '\\') {
                result.push_back(c);
                continue;
            }
            char escaped = take();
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
                    unsigned int cp = parseHex4();
                    if (cp >= 0xd800 && cp <= 0xdbff) {
                        if (pos_ + 2 > text_.size() || text_[pos_] != '\\' || text_[pos_ + 1] != 'u')
                            throw std::runtime_error("Invalid surrogate pair");
                        pos_ += 2;
                        unsigned int low = parseHex4();
                        if (low < 0xdc00 || low > 0xdfff) throw std::runtime_error("Invalid surrogate pair");
                        cp = 0x10000 + ((cp - 0xd800) << 10) + (low - 0xdc00);
                    } else if (cp >= 0xdc00 && cp <= 0xdfff) {
                        throw std::runtime_error("Invalid surrogate pair");
                    }
                    appendUtf8(result, cp);
                    break;
                }
                default: throw std::runtime_error("Invalid string escape");
            }
        }
        throw std::runtime_error("Unterminated string");
    }

    Json parseNumber() {
        std::size_t start = pos_;
        if (pos_ < text_.size() && text_[pos_] == '-') ++pos_;
        if (pos_ < text_.size() && text_[pos_] == '0') {
            ++pos_;
        } else {
            if (pos_ >= text_.size() || text_[pos_] < '1' || text_[pos_] > '9')
                throw std::runtime_error("Invalid number");
            while (pos_ < text_.size() && text_[pos_] >= '0' && text_[pos_] <= '9') ++pos_;
        }
        if (pos_ < text_.size() && text_[pos_] == '.') {
            ++pos_;
            if (pos_ >= text_.size() || text_[pos_] < '0' || text_[pos_] > '9')
                throw std::runtime_error("Invalid number");
            while (pos_ < text_.size() && text_[pos_] >= '0' && text_[pos_] <= '9') ++pos_;
        }
        if (pos_ < text_.size() && (text_[pos_] == 'e' || text_[pos_] == 'E')) {
            ++pos_;
            if (pos_ < text_.size() && (text_[pos_] == '+' || text_[pos_] == '-')) ++pos_;
            if (pos_ >= text_.size() || text_[pos_] < '0' || text_[pos_] > '9')
                throw std::runtime_error("Invalid number");
            while (pos_ < text_.size() && text_[pos_] >= '0' && text_[pos_] <= '9') ++pos_;
        }
        try {
            return Json(std::stod(text_.substr(start, pos_ - start)));
        } catch (...) {
            throw std::runtime_error("Invalid number");
        }
    }

    Json parseValue() {
        skipWhitespace();
        if (pos_ >= text_.size()) throw std::runtime_error("Unexpected end of JSON");
        char c = text_[pos_];
        if (c == '"') return Json(parseString());
        if (c == '{') {
            ++pos_;
            Json::Object object;
            skipWhitespace();
            if (pos_ < text_.size() && text_[pos_] == '}') {
                ++pos_;
                return Json(std::move(object));
            }
            while (true) {
                skipWhitespace();
                if (pos_ >= text_.size() || text_[pos_] != '"') throw std::runtime_error("Expected object key");
                std::string key = parseString();
                skipWhitespace();
                if (take() != ':') throw std::runtime_error("Expected colon");
                object.emplace_back(std::move(key), parseValue());
                skipWhitespace();
                char separator = take();
                if (separator == '}') break;
                if (separator != ',') throw std::runtime_error("Expected comma");
            }
            return Json(std::move(object));
        }
        if (c == '[') {
            ++pos_;
            Json::Array array;
            skipWhitespace();
            if (pos_ < text_.size() && text_[pos_] == ']') {
                ++pos_;
                return Json(std::move(array));
            }
            while (true) {
                array.push_back(parseValue());
                skipWhitespace();
                char separator = take();
                if (separator == ']') break;
                if (separator != ',') throw std::runtime_error("Expected comma");
            }
            return Json(std::move(array));
        }
        if (consume("true")) return Json(true);
        if (consume("false")) return Json(false);
        if (consume("null")) return Json(nullptr);
        if (c == '-' || (c >= '0' && c <= '9')) return parseNumber();
        throw std::runtime_error("Invalid JSON value");
    }
};

static std::string escapeJson(const std::string& value) {
    std::ostringstream out;
    out << '"';
    for (unsigned char c : value) {
        switch (c) {
            case '"': out << "\\\""; break;
            case '\\': out << "\\\\"; break;
            case '\b': out << "\\b"; break;
            case '\f': out << "\\f"; break;
            case '\n': out << "\\n"; break;
            case '\r': out << "\\r"; break;
            case '\t': out << "\\t"; break;
            default:
                if (c < 0x20) {
                    out << "\\u" << std::hex << std::setw(4) << std::setfill('0')
                        << static_cast<int>(c) << std::dec << std::setfill('0');
                } else {
                    out << static_cast<char>(c);
                }
        }
    }
    out << '"';
    return out.str();
}

static std::string dumpJson(const Json& json, int indent = 0, int depth = 0) {
    const std::string pad(static_cast<std::size_t>(depth * indent), ' ');
    const std::string childPad(static_cast<std::size_t>((depth + 1) * indent), ' ');

    if (std::holds_alternative<std::nullptr_t>(json.value)) return "null";
    if (std::holds_alternative<bool>(json.value)) return std::get<bool>(json.value) ? "true" : "false";
    if (std::holds_alternative<double>(json.value)) {
        double number = std::get<double>(json.value);
        if (number == 0) return "0";
        std::ostringstream out;
        out << std::setprecision(15) << number;
        return out.str();
    }
    if (std::holds_alternative<std::string>(json.value)) return escapeJson(std::get<std::string>(json.value));
    if (std::holds_alternative<Json::Array>(json.value)) {
        const auto& array = std::get<Json::Array>(json.value);
        if (array.empty()) return "[]";
        std::ostringstream out;
        out << "[\n";
        for (std::size_t i = 0; i < array.size(); ++i) {
            out << childPad << dumpJson(array[i], indent, depth + 1);
            if (i + 1 != array.size()) out << ',';
            out << '\n';
        }
        out << pad << ']';
        return out.str();
    }
    const auto& object = std::get<Json::Object>(json.value);
    if (object.empty()) return "{}";
    std::ostringstream out;
    out << "{\n";
    for (std::size_t i = 0; i < object.size(); ++i) {
        out << childPad << escapeJson(object[i].first) << ": "
            << dumpJson(object[i].second, indent, depth + 1);
        if (i + 1 != object.size()) out << ',';
        out << '\n';
    }
    out << pad << '}';
    return out.str();
}

struct NodeConfig {
    std::string id;
    bool alwaysAvailable;
    std::string capacity;
    int priority;
    bool hasCapacity;
    bool hasPriority;
    std::string description;
    std::string device;
    bool hasDescription;
    bool hasDevice;

    Json toJson() const {
        Json::Object object;
        object.emplace_back("always_available", Json(alwaysAvailable));
        if (hasCapacity) object.emplace_back("capacity", Json(capacity));
        if (hasPriority) object.emplace_back("priority", Json(priority));
        if (hasDescription) object.emplace_back("description", Json(description));
        if (hasDevice) object.emplace_back("device", Json(device));
        return Json(std::move(object));
    }
};

static const std::vector<NodeConfig> NODES = {
    {"node1", true, "medium", 3, true, true, "Gateway", "", true, false},
    {"node2", false, "high", 1, true, true, "ARM Server", "", true, false},
    {"node3", false, "medium", 4, true, true, "AMD Server", "", true, false},
    {"node4", false, "low", 5, true, true, "", "Redmi Note 11S", false, true},
    {"node5", false, "high", 2, true, true, "", "openclaw-node5-abstractions (Lenovo)", false, true},
    {"node6", false, "", 0, false, false, "", "Lenovo (Docker)", false, true}
};

static const std::map<std::string, std::vector<std::string>> NODE_NAMES = {
    {"node2", {"openclaw-node2", "arm64-node", "v2202604104722449961",
               "v2202604104722449961.taild25fea.ts.net", "100.82.198.122"}},
    {"node3", {"openclaw-node3", "openclaw-node3.taild25fea.ts.net", "100.73.154.125"}},
    {"node4", {"openclaw-node4", "redmi-note-11s", "redmi-note-11s.taild25fea.ts.net", "100.94.134.39"}},
    {"node5", {"openclaw-node5-abstractions",
               "7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202"}},
    {"node6", {"openclaw-node6"}}
};

static std::string lowerString(std::string value) {
    std::transform(value.begin(), value.end(), value.begin(),
                   [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    return value;
}

static std::string pythonString(const Json* value) {
    if (!value) return "";
    if (std::holds_alternative<std::string>(value->value)) return std::get<std::string>(value->value);
    if (std::holds_alternative<std::nullptr_t>(value->value)) return "None";
    if (std::holds_alternative<bool>(value->value)) return std::get<bool>(value->value) ? "True" : "False";
    if (std::holds_alternative<double>(value->value)) {
        std::ostringstream out;
        out << std::setprecision(15) << std::get<double>(value->value);
        return out.str();
    }
    return value->isArray() ? "[]" : "{}";
}

static bool runOpenclaw(std::string& output) {
    int pipefd[2];
    if (pipe(pipefd) != 0) return false;

    pid_t pid = fork();
    if (pid < 0) {
        close(pipefd[0]);
        close(pipefd[1]);
        return false;
    }

    if (pid == 0) {
        dup2(pipefd[1], STDOUT_FILENO);
        int devnull = open("/dev/null", O_WRONLY);
        if (devnull >= 0) dup2(devnull, STDERR_FILENO);
        close(pipefd[0]);
        close(pipefd[1]);
        if (devnull >= 0) close(devnull);
        char* const argv[] = {
            const_cast<char*>("openclaw"),
            const_cast<char*>("nodes"),
            const_cast<char*>("status"),
            const_cast<char*>("--json"),
            nullptr
        };
        execvp(argv[0], argv);
        _exit(127);
    }

    close(pipefd[1]);
    int flags = fcntl(pipefd[0], F_GETFL, 0);
    if (flags >= 0) fcntl(pipefd[0], F_SETFL, flags | O_NONBLOCK);

    const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(10);
    bool eof = false;
    bool timedOut = false;
    int status = 0;
    bool childExited = false;
    char buffer[4096];

    while (!eof || !childExited) {
        auto now = std::chrono::steady_clock::now();
        if (now >= deadline && !childExited) {
            timedOut = true;
            kill(pid, SIGKILL);
            while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
            childExited = true;
        }

        if (!eof && !timedOut) {
            int timeoutMs = 100;
            auto remaining = std::chrono::duration_cast<std::chrono::milliseconds>(deadline - now).count();
            if (remaining < timeoutMs) timeoutMs = static_cast<int>(std::max<long long>(0, remaining));
            struct pollfd pfd;
            pfd.fd = pipefd[0];
            pfd.events = POLLIN | POLLHUP;
            pfd.revents = 0;
            int pollResult;
            do {
                pollResult = poll(&pfd, 1, timeoutMs);
            } while (pollResult < 0 && errno == EINTR);

            if (pollResult > 0 && (pfd.revents & (POLLIN | POLLHUP | POLLERR))) {
                while (true) {
                    ssize_t count = read(pipefd[0], buffer, sizeof(buffer));
                    if (count > 0) output.append(buffer, static_cast<std::size_t>(count));
                    else if (count == 0) {
                        eof = true;
                        break;
                    } else {
                        if (errno == EAGAIN || errno == EWOULDBLOCK) break;
                        if (errno == EINTR) continue;
                        eof = true;
                        break;
                    }
                }
            }
        }

        if (!childExited) {
            pid_t result = waitpid(pid, &status, WNOHANG);
            if (result == pid) childExited = true;
            else if (result < 0 && errno != EINTR) {
                childExited = true;
                status = -1;
            }
        }

        if (childExited && !eof) {
            while (true) {
                ssize_t count = read(pipefd[0], buffer, sizeof(buffer));
                if (count > 0) output.append(buffer, static_cast<std::size_t>(count));
                else if (count == 0) {
                    eof = true;
                    break;
                } else {
                    if (errno == EINTR) continue;
                    if (errno == EAGAIN || errno == EWOULDBLOCK) break;
                    eof = true;
                    break;
                }
            }
            if (!eof) {
                pollfd pfd{pipefd[0], POLLIN | POLLHUP, 0};
                poll(&pfd, 1, 50);
            }
        }
    }

    close(pipefd[0]);
    return !timedOut && status != -1 && WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

static bool fetchNodeStatus(std::map<std::string, bool>& states) {
    std::string output;
    if (!runOpenclaw(output)) return false;

    try {
        Json payload = JsonParser(output).parse();
        const Json* nodes = payload.get("nodes");
        if (!payload.isObject() || !nodes || !nodes->isArray()) return false;

        for (const auto& entry : NODE_NAMES) states[entry.first] = false;

        for (const Json& item : std::get<Json::Array>(nodes->value)) {
            if (!item.isObject()) continue;
            std::vector<std::string> names;
            for (const char* key : {"displayName", "nodeId", "remoteIp"}) {
                names.push_back(lowerString(pythonString(item.get(key))));
            }

            const Json* connected = item.get("connected");
            bool isConnected = connected && connected->isBool() && std::get<bool>(connected->value);
            if (!isConnected) continue;

            for (const auto& entry : NODE_NAMES) {
                for (const std::string& alias : entry.second) {
                    if (std::find(names.begin(), names.end(), alias) != names.end()) {
                        states[entry.first] = true;
                        break;
                    }
                }
            }
        }
        states["node1"] = true;
        return true;
    } catch (...) {
        return false;
    }
}

struct NodeStatus {
    std::string id;
    bool online;
    bool available;
    std::string response;

    Json toJson() const {
        return Json(Json::Object{
            {"id", Json(id)},
            {"online", Json(online)},
            {"available", Json(available)},
            {"response", Json(response)}
        });
    }
};

static NodeStatus checkNodeStatus(const std::string& nodeId) {
    std::map<std::string, bool> states;
    if (!fetchNodeStatus(states)) return {nodeId, false, false, "Status unbekannt"};
    auto it = states.find(nodeId);
    bool online = it != states.end() && it->second;
    return {nodeId, online, online, online ? "Verbunden" : "Nicht verbunden"};
}

static std::string timestampIso() {
    auto now = std::chrono::system_clock::now();
    std::time_t time = std::chrono::system_clock::to_time_t(now);
    std::tm local{};
    localtime_r(&time, &local);
    char buffer[32];
    std::strftime(buffer, sizeof(buffer), "%Y-%m-%dT%H:%M:%S", &local);
    return buffer;
}

static std::string timestampTable() {
    auto now = std::chrono::system_clock::now();
    std::time_t time = std::chrono::system_clock::to_time_t(now);
    std::tm local{};
    localtime_r(&time, &local);
    char buffer[32];
    std::strftime(buffer, sizeof(buffer), "%Y-%m-%d %H:%M:%S", &local);
    return buffer;
}

static std::string padded(const std::string& text, std::size_t width) {
    if (text.size() >= width) return text;
    return text + std::string(width - text.size(), ' ');
}

static void printTable(const std::vector<NodeStatus>& statuses) {
    std::cout << "\n" << std::string(90, '=') << "\n";
    std::cout << padded("Node", 8) << " " << padded("Status", 12) << " "
              << padded("Verfügbar", 12) << " " << padded("Kapazität", 10) << " "
              << padded("Priorität", 10) << " " << "Gerät/Beschreibung\n";
    std::cout << std::string(90, '=') << "\n";

    for (const auto& status : statuses) {
        const auto& config = *std::find_if(NODES.begin(), NODES.end(),
            [&](const NodeConfig& node) { return node.id == status.id; });
        std::string statusIcon = status.online ? "🟢 Online" : "🔴 Offline";
        std::string availableIcon = status.available ? "✅ Ja" : "❌ Nein";
        std::string capacity = config.hasCapacity ? config.capacity : "unknown";
        std::string priority = config.hasPriority ? std::to_string(config.priority) : "-";
        std::string device = config.hasDevice ? config.device : (config.hasDescription ? config.description : "");

        std::cout << padded(status.id, 8) << " " << padded(statusIcon, 12) << " "
                  << padded(availableIcon, 12) << " " << padded(capacity, 10) << " "
                  << padded(priority, 10) << " " << device << "\n";
    }

    std::cout << std::string(90, '=') << "\n";
    std::cout << "\nGeprüft am: " << timestampTable() << "\n";
}

static Json::Object statusMap(const std::vector<NodeStatus>& statuses) {
    Json::Object nodes;
    for (const auto& status : statuses) nodes.emplace_back(status.id, status.toJson());
    return nodes;
}

static void printJson(const std::vector<NodeStatus>& statuses) {
    Json::Object nodes;
    for (const auto& status : statuses) {
        const auto& config = *std::find_if(NODES.begin(), NODES.end(),
            [&](const NodeConfig& node) { return node.id == status.id; });
        nodes.emplace_back(status.id, Json(Json::Object{
            {"status", status.toJson()},
            {"config", config.toJson()}
        }));
    }
    Json output(Json::Object{
        {"timestamp", Json(timestampIso())},
        {"nodes", Json(std::move(nodes))}
    });
    std::cout << dumpJson(output, 2) << "\n";
}

static int usageError(const std::string& message) {
    std::cerr << "usage: check_nodes [--format {table,json}] [--save SAVE]\n"
              << "check_nodes: error: " << message << "\n";
    return 2;
}

int main(int argc, char* argv[]) {
    std::string format = "table";
    std::string savePath;

    for (int i = 1; i < argc; ++i) {
        std::string argument = argv[i];
        if (argument == "--format" || argument == "-f") {
            if (i + 1 >= argc) return usageError("argument " + argument + ": expected one argument");
            format = argv[++i];
            if (format != "table" && format != "json")
                return usageError("argument " + argument + ": invalid choice: '" + format + "' (choose from 'table', 'json')");
        } else if (argument == "--save" || argument == "-s") {
            if (i + 1 >= argc) return usageError("argument " + argument + ": expected one argument");
            savePath = argv[++i];
        } else if (argument == "--help" || argument == "-h") {
            std::cout << "usage: check_nodes [--format {table,json}] [--save SAVE]\n"
                      << "\nCheck all node statuses\n"
                      << "\noptions:\n"
                      << "  -h, --help            show this help message and exit\n"
                      << "  -f {table,json}, --format {table,json}\n"
                      << "                        Output format\n"
                      << "  -s SAVE, --save SAVE  Save to file\n";
            return 0;
        } else {
            return usageError("unrecognized arguments: " + argument);
        }
    }

    std::cout << "🔍 Prüfe Node-Status...\n";

    std::vector<std::string> nodeIds;
    for (const auto& node : NODES) nodeIds.push_back(node.id);
    std::sort(nodeIds.begin(), nodeIds.end());

    std::vector<NodeStatus> statuses;
    for (const auto& nodeId : nodeIds) {
        std::cout << "  → " << nodeId << "... " << std::flush;
        NodeStatus status = checkNodeStatus(nodeId);
        statuses.push_back(status);
        std::cout << (status.online ? "✓" : "✗") << "\n";
    }

    if (format == "table") printTable(statuses);
    else printJson(statuses);

    if (!savePath.empty()) {
        Json output(Json::Object{
            {"timestamp", Json(timestampIso())},
            {"nodes", Json(statusMap(statuses))}
        });
        FILE* file = std::fopen(savePath.c_str(), "w");
        if (!file) {
            std::perror(savePath.c_str());
            return 1;
        }
        std::string serialized = dumpJson(output, 2) + "\n";
        std::fwrite(serialized.data(), 1, serialized.size(), file);
        std::fclose(file);
        std::cout << "\n💾 Gespeichert: " << savePath << "\n";
    }

    int onlineCount = 0;
    for (const auto& status : statuses) if (status.online) ++onlineCount;
    std::cout << "\n📊 Zusammenfassung: " << onlineCount << "/" << statuses.size()
              << " Nodes online\n";
    return 0;
}
