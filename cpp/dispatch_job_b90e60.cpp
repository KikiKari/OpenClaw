// abstraction-provenance: {"artifact_sha256": "b33e8c0e117e679dfc1d1bd5d45b5b965d92779f7d7943e3d82aed9b5810f7ec", "source_sha256": "b90e6088073aafc8bfc77b52ab627566c84180d458ce85805f058c9c9482dc0a", "target_language": "cpp"}
// dispatch_job.py — portiert nach cpp
// Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/dispatch_job.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <algorithm>
#include <array>
#include <cerrno>
#include <chrono>
#include <cctype>
#include <csignal>
#include <cstdlib>
#include <filesystem>
#include <functional>
#include <iostream>
#include <map>
#include <optional>
#include <poll.h>
#include <random>
#include <set>
#include <sstream>
#include <stdexcept>
#include <string>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#include <variant>
#include <vector>

using JsonArray = std::vector<struct Json>;
using JsonObject = std::map<std::string, struct Json>;

struct Json {
    using Value = std::variant<std::nullptr_t, bool, double, std::string, JsonArray, JsonObject>;
    Value value;

    Json() : value(nullptr) {}
    Json(std::nullptr_t) : value(nullptr) {}
    Json(bool v) : value(v) {}
    Json(int v) : value(static_cast<double>(v)) {}
    Json(double v) : value(v) {}
    Json(const char* v) : value(std::string(v)) {}
    Json(std::string v) : value(std::move(v)) {}
    Json(JsonArray v) : value(std::move(v)) {}
    Json(JsonObject v) : value(std::move(v)) {}

    bool is_null() const { return std::holds_alternative<std::nullptr_t>(value); }
    bool is_bool() const { return std::holds_alternative<bool>(value); }
    bool is_string() const { return std::holds_alternative<std::string>(value); }
    bool is_array() const { return std::holds_alternative<JsonArray>(value); }
    bool is_object() const { return std::holds_alternative<JsonObject>(value); }

    const Json* get(const std::string& key) const {
        if (!is_object()) return nullptr;
        const auto& object = std::get<JsonObject>(value);
        auto it = object.find(key);
        return it == object.end() ? nullptr : &it->second;
    }

    std::string string_or(const std::string& fallback = "") const {
        return is_string() ? std::get<std::string>(value) : fallback;
    }
};

class JsonParser {
public:
    explicit JsonParser(const std::string& input) : input_(input) {}

    Json parse() {
        skip_whitespace();
        Json result = parse_value();
        skip_whitespace();
        if (position_ != input_.size()) throw std::runtime_error("invalid JSON");
        return result;
    }

private:
    const std::string& input_;
    std::size_t position_ = 0;

    void skip_whitespace() {
        while (position_ < input_.size() &&
               std::isspace(static_cast<unsigned char>(input_[position_]))) {
            ++position_;
        }
    }

    char peek() const {
        return position_ < input_.size() ? input_[position_] : '\0';
    }

    char take() {
        if (position_ >= input_.size()) throw std::runtime_error("invalid JSON");
        return input_[position_++];
    }

    void expect(char c) {
        if (take() != c) throw std::runtime_error("invalid JSON");
    }

    Json parse_value() {
        skip_whitespace();
        switch (peek()) {
            case '{': return parse_object();
            case '[': return parse_array();
            case '"': return Json(parse_string());
            case 't': parse_literal("true"); return Json(true);
            case 'f': parse_literal("false"); return Json(false);
            case 'n': parse_literal("null"); return Json(nullptr);
            default: return parse_number();
        }
    }

    void parse_literal(const char* literal) {
        while (*literal) {
            if (take() != *literal++) throw std::runtime_error("invalid JSON");
        }
    }

    Json parse_object() {
        expect('{');
        skip_whitespace();
        JsonObject object;
        if (peek() == '}') {
            take();
            return object;
        }
        while (true) {
            skip_whitespace();
            if (peek() != '"') throw std::runtime_error("invalid JSON");
            std::string key = parse_string();
            skip_whitespace();
            expect(':');
            object[key] = parse_value();
            skip_whitespace();
            char c = take();
            if (c == '}') break;
            if (c != ',') throw std::runtime_error("invalid JSON");
        }
        return object;
    }

    Json parse_array() {
        expect('[');
        skip_whitespace();
        JsonArray array;
        if (peek() == ']') {
            take();
            return array;
        }
        while (true) {
            array.push_back(parse_value());
            skip_whitespace();
            char c = take();
            if (c == ']') break;
            if (c != ',') throw std::runtime_error("invalid JSON");
        }
        return array;
    }

    static void append_utf8(std::string& out, unsigned int codepoint) {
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

    unsigned int parse_hex4() {
        unsigned int result = 0;
        for (int i = 0; i < 4; ++i) {
            char c = take();
            result <<= 4;
            if (c >= '0' && c <= '9') result |= static_cast<unsigned int>(c - '0');
            else if (c >= 'a' && c <= 'f') result |= static_cast<unsigned int>(c - 'a' + 10);
            else if (c >= 'A' && c <= 'F') result |= static_cast<unsigned int>(c - 'A' + 10);
            else throw std::runtime_error("invalid JSON escape");
        }
        return result;
    }

    std::string parse_string() {
        expect('"');
        std::string result;
        while (true) {
            char c = take();
            if (c == '"') break;
            if (static_cast<unsigned char>(c) < 0x20) throw std::runtime_error("invalid JSON string");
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
                    unsigned int cp = parse_hex4();
                    if (cp >= 0xD800 && cp <= 0xDBFF) {
                        if (take() != '\\' || take() != 'u') throw std::runtime_error("invalid JSON surrogate");
                        unsigned int low = parse_hex4();
                        if (low < 0xDC00 || low > 0xDFFF) throw std::runtime_error("invalid JSON surrogate");
                        cp = 0x10000 + ((cp - 0xD800) << 10) + (low - 0xDC00);
                    } else if (cp >= 0xDC00 && cp <= 0xDFFF) {
                        throw std::runtime_error("invalid JSON surrogate");
                    }
                    append_utf8(result, cp);
                    break;
                }
                default: throw std::runtime_error("invalid JSON escape");
            }
        }
        return result;
    }

    Json parse_number() {
        std::size_t start = position_;
        if (peek() == '-') ++position_;
        if (peek() == '0') {
            ++position_;
        } else {
            if (!std::isdigit(static_cast<unsigned char>(peek()))) throw std::runtime_error("invalid JSON number");
            while (std::isdigit(static_cast<unsigned char>(peek()))) ++position_;
        }
        if (peek() == '.') {
            ++position_;
            if (!std::isdigit(static_cast<unsigned char>(peek()))) throw std::runtime_error("invalid JSON number");
            while (std::isdigit(static_cast<unsigned char>(peek()))) ++position_;
        }
        if (peek() == 'e' || peek() == 'E') {
            ++position_;
            if (peek() == '+' || peek() == '-') ++position_;
            if (!std::isdigit(static_cast<unsigned char>(peek()))) throw std::runtime_error("invalid JSON number");
            while (std::isdigit(static_cast<unsigned char>(peek()))) ++position_;
        }
        std::size_t consumed = 0;
        double number = std::stod(input_.substr(start, position_ - start), &consumed);
        if (consumed != position_ - start) throw std::runtime_error("invalid JSON number");
        return Json(number);
    }
};

const std::map<std::string, std::set<std::string>>& node_names() {
    static const std::map<std::string, std::set<std::string>> names = {
        {"node2", {"openclaw-node2", "arm64-node", "v2202604104722449961",
                   "v2202604104722449961.taild25fea.ts.net", "100.82.198.122"}},
        {"node3", {"openclaw-node3", "openclaw-node3.taild25fea.ts.net", "100.73.154.125"}},
        {"node4", {"openclaw-node4", "redmi-note-11s", "redmi-note-11s.taild25fea.ts.net", "100.94.134.39"}},
        {"node5", {"openclaw-node5-abstractions",
                   "7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202"}},
        {"node6", {"openclaw-node6"}}
    };
    return names;
}

static bool command_output(const std::vector<std::string>& arguments,
                           std::string& output,
                           std::chrono::seconds timeout) {
    int pipefd[2];
    if (pipe(pipefd) != 0) return false;

    pid_t child = fork();
    if (child < 0) {
        close(pipefd[0]);
        close(pipefd[1]);
        return false;
    }
    if (child == 0) {
        close(pipefd[0]);
        dup2(pipefd[1], STDOUT_FILENO);
        close(pipefd[1]);
        int nullfd = open("/dev/null", O_WRONLY);
        if (nullfd >= 0) {
            dup2(nullfd, STDERR_FILENO);
            close(nullfd);
        }
        std::vector<char*> argv;
        argv.reserve(arguments.size() + 1);
        for (const auto& arg : arguments) argv.push_back(const_cast<char*>(arg.c_str()));
        argv.push_back(nullptr);
        execvp(argv[0], argv.data());
        _exit(127);
    }

    close(pipefd[1]);
    int flags = fcntl(pipefd[0], F_GETFL, 0);
    if (flags >= 0) fcntl(pipefd[0], F_SETFL, flags | O_NONBLOCK);

    const auto deadline = std::chrono::steady_clock::now() + timeout;
    bool eof = false;
    bool timed_out = false;
    int status = 0;
    bool child_done = false;
    char buffer[4096];

    while (!eof || !child_done) {
        auto now = std::chrono::steady_clock::now();
        if (!child_done && now >= deadline) {
            timed_out = true;
            kill(child, SIGKILL);
        }

        if (!eof) {
            pollfd descriptor{pipefd[0], static_cast<short>(POLLIN | POLLHUP), 0};
            int wait_ms = 50;
            if (!child_done && now < deadline) {
                auto remaining = std::chrono::duration_cast<std::chrono::milliseconds>(deadline - now).count();
                wait_ms = static_cast<int>(std::max<long long>(0, std::min<long long>(50, remaining)));
            }
            int poll_result = poll(&descriptor, 1, wait_ms);
            if (poll_result > 0 && (descriptor.revents & (POLLIN | POLLHUP))) {
                while (true) {
                    ssize_t count = read(pipefd[0], buffer, sizeof(buffer));
                    if (count > 0) output.append(buffer, static_cast<std::size_t>(count));
                    else if (count == 0) {
                        eof = true;
                        break;
                    } else if (errno == EAGAIN || errno == EWOULDBLOCK) {
                        break;
                    } else if (errno == EINTR) {
                        continue;
                    } else {
                        eof = true;
                        break;
                    }
                }
            }
        }

        if (!child_done) {
            pid_t result = waitpid(child, &status, WNOHANG);
            if (result == child) child_done = true;
            else if (result < 0 && errno != EINTR) child_done = true;
        }
        if (timed_out && child_done && !eof) {
            while (true) {
                ssize_t count = read(pipefd[0], buffer, sizeof(buffer));
                if (count > 0) output.append(buffer, static_cast<std::size_t>(count));
                else {
                    eof = true;
                    break;
                }
            }
        }
    }

    close(pipefd[0]);
    if (!child_done) waitpid(child, &status, 0);
    return !timed_out && WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

std::optional<std::map<std::string, bool>> fetch_node_status() {
    try {
        std::string output;
        if (!command_output({"openclaw", "nodes", "status", "--json"}, output,
                            std::chrono::seconds(10))) {
            return std::nullopt;
        }

        Json payload = JsonParser(output).parse();
        if (!payload.is_object()) return std::nullopt;
        const Json* nodes_value = payload.get("nodes");
        if (!nodes_value || !nodes_value->is_array()) return std::nullopt;

        std::map<std::string, bool> states;
        for (const auto& entry : node_names()) states[entry.first] = false;

        for (const Json& item : std::get<JsonArray>(nodes_value->value)) {
            if (!item.is_object()) continue;
            std::set<std::string> names;
            for (const char* key : {"displayName", "nodeId", "remoteIp"}) {
                const Json* value = item.get(key);
                std::string name;
                if (!value) {
                    name = "";
                } else if (value->is_string()) {
                    name = std::get<std::string>(value->value);
                } else if (value->is_null()) {
                    name = "none";
                } else if (value->is_bool()) {
                    name = std::get<bool>(value->value) ? "true" : "false";
                } else if (std::holds_alternative<double>(value->value)) {
                    std::ostringstream stream;
                    stream << std::get<double>(value->value);
                    name = stream.str();
                } else {
                    name = value->is_array() ? "[]" : "{}";
                }
                std::transform(name.begin(), name.end(), name.begin(),
                               [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
                names.insert(std::move(name));
            }

            const Json* connected = item.get("connected");
            if (!connected || !connected->is_bool() || !std::get<bool>(connected->value)) continue;

            for (const auto& entry : node_names()) {
                for (const auto& alias : entry.second) {
                    if (names.count(alias)) {
                        states[entry.first] = true;
                        break;
                    }
                }
            }
        }

        states["node1"] = true;
        return states;
    } catch (...) {
        return std::nullopt;
    }
}

static std::uintmax_t job_weight_bytes(const std::filesystem::path& script_path,
                                       std::size_t target_langs_count) {
    return std::filesystem::file_size(script_path) * target_langs_count;
}

class JobDispatcher {
public:
    std::string get_job_weight(const std::filesystem::path& script_path,
                               std::size_t target_langs_count = 1) const {
        if (!std::filesystem::exists(script_path)) return "medium";
        const auto total_work = job_weight_bytes(script_path, target_langs_count);
        if (total_work > 50000) return "heavy";
        if (total_work > 10000) return "medium";
        return "light";
    }

    std::optional<std::string> select_node(const std::string& job_weight) const {
        std::vector<std::string> preferred;
        if (job_weight == "heavy") {
            preferred = {"node1", "node2", "node5", "node6"};
        } else if (job_weight == "medium") {
            preferred = {"node1", "node2", "node3", "node6"};
        } else if (job_weight == "light") {
            preferred = {"node2", "node1", "node3", "node4"};
        } else {
            throw std::invalid_argument("Unknown job weight: " + job_weight);
        }

        auto states = fetch_node_status();
        for (const auto& node_id : preferred) {
            if (states && states->count(node_id) && states->at(node_id)) return node_id;
        }
        return std::nullopt;
    }

    bool check_node_available(const std::string& node_id) const {
        auto states = fetch_node_status();
        return states && states->count(node_id) && states->at(node_id);
    }

    std::string execute_translation(
        const Json& job,
        const std::function<Json(const Json&)>& transport) const {
        return ::execute_translation(job, transport);
    }

    bool _check_mobile_online() const {
        return check_node_available("node4");
    }

    Json dispatch(const std::filesystem::path& job_script,
                  std::optional<std::vector<std::string>> target_langs = std::nullopt,
                  std::optional<std::string> source_text = std::nullopt,
                  std::optional<std::string> source_language = std::nullopt) const {
        if (!target_langs) target_langs = std::vector<std::string>{"perl5"};

        std::string weight = get_job_weight(job_script, target_langs->size());
        auto selected_node = select_node(weight);

        JsonArray translation_jobs;
        for (const auto& language : *target_langs) {
            JsonObject job{
                {"job_id", Json(generate_uuid())},
                {"source", Json(job_script.string())},
                {"target_language", Json(language)},
                {"selected_node", selected_node ? Json(*selected_node) : Json(nullptr)}
            };
            if (source_text) job["source_text"] = Json(*source_text);
            if (source_language) job["source_language"] = Json(*source_language);
            translation_jobs.emplace_back(std::move(job));
        }

        JsonArray languages;
        for (const auto& language : *target_langs) languages.emplace_back(language);

        JsonObject result{
            {"job", Json(job_script.string())},
            {"weight", Json(weight)},
            {"selected_node", selected_node ? Json(*selected_node) : Json(nullptr)},
            {"target_langs", Json(std::move(languages))},
            {"translation_jobs", Json(std::move(translation_jobs))},
            {"status", Json(selected_node ? "selected" : "unavailable")}
        };
        return Json(std::move(result));
    }

private:
    static std::string generate_uuid() {
        static thread_local std::mt19937_64 generator(std::random_device{}());
        std::array<unsigned char, 16> bytes{};
        for (auto& byte : bytes) byte = static_cast<unsigned char>(generator() & 0xFF);
        bytes[6] = static_cast<unsigned char>((bytes[6] & 0x0F) | 0x40);
        bytes[8] = static_cast<unsigned char>((bytes[8] & 0x3F) | 0x80);

        const char* hex = "0123456789abcdef";
        std::string result;
        for (std::size_t i = 0; i < bytes.size(); ++i) {
            if (i == 4 || i == 6 || i == 8 || i == 10) result.push_back('-');
            result.push_back(hex[bytes[i] >> 4]);
            result.push_back(hex[bytes[i] & 0x0F]);
        }
        return result;
    }
};

std::string execute_translation(const Json& job,
                                const std::function<Json(const Json&)>& transport) {
    const Json* selected_node = job.get("selected_node");
    if (!selected_node || selected_node->is_null() || !transport) {
        throw std::runtime_error("no verified node or authorized translation transport");
    }

    Json response = transport(job);
    if (!response.is_object()) throw std::invalid_argument("invalid transport response");

    for (const std::string& key : {"job_id", "selected_node", "target_language"}) {
        const Json* expected = job.get(key);
        const Json* actual = response.get(key);
        if ((expected == nullptr) != (actual == nullptr) ||
            (expected && actual && expected->value != actual->value)) {
            throw std::invalid_argument("transport response does not match job");
        }
    }

    const Json* status = response.get("status");
    const Json* code = response.get("code");
    if (!status || !status->is_string() || std::get<std::string>(status->value) != "ok" ||
        !code || !code->is_string()) {
        throw std::invalid_argument("translation did not complete with code");
    }

    const std::string& code_string = std::get<std::string>(code->value);
    if (std::all_of(code_string.begin(), code_string.end(),
                    [](unsigned char c) { return std::isspace(c); })) {
        throw std::invalid_argument("translation did not complete with code");
    }
    return code_string;
}

Json dispatch_abstraction_job(const std::filesystem::path& job_script,
                              const std::vector<std::string>& target_langs) {
    JobDispatcher dispatcher;
    return dispatcher.dispatch(job_script, target_langs);
}

int gateway_pass_limit(const std::string& node,
                       const Json& available,
                       const std::string& current,
                       const Json& busy) {
    static const std::set<std::string> nodes = {
        "node1", "node2", "node3", "node4", "node5", "node6"
    };
    if (!nodes.count(node) || !available.is_object()) return 0;

    const Json* node_available = available.get(node);
    if (!node_available || !node_available->is_bool() ||
        !std::get<bool>(node_available->value)) {
        return 0;
    }

    const Json* node_ids = available.get("node_ids");
    if (!node_ids || !node_ids->is_object()) return 0;
    const Json* device = node_ids->get(node);
    if (!device || !device->is_string() || std::get<std::string>(device->value).empty() ||
        std::get<std::string>(device->value) != current) {
        return 0;
    }

    if (!std::holds_alternative<double>(busy.value)) return 0;
    double busy_number = std::get<double>(busy.value);
    if (busy_number < 0 || std::floor(busy_number) != busy_number) return 0;

    if (busy_number >= 4) return 0;
    return std::max(0, 4 - static_cast<int>(busy_number));
}

static std::vector<std::string> split_languages(const std::string& langs) {
    std::vector<std::string> result;
    std::size_t start = 0;
    while (true) {
        std::size_t comma = langs.find(',', start);
        if (comma == std::string::npos) {
            result.push_back(langs.substr(start));
            break;
        }
        result.push_back(langs.substr(start, comma - start));
        start = comma + 1;
    }
    return result;
}

int main(int argc, char* argv[]) {
    std::optional<std::string> job_arg;
    std::string langs_arg = "perl5";
    std::optional<std::string> forced_weight;
    bool execute = false;

    auto print_usage = [&]() {
        std::cout << "usage: " << argv[0]
                  << " --job JOB [--langs LANGS] [--weight {light,medium,heavy}] [--execute]\n"
                  << "Dispatch job to optimal node\n";
    };

    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "--help" || arg == "-h") {
            print_usage();
            return 0;
        } else if (arg == "--job" || arg == "-j") {
            if (i + 1 >= argc) {
                std::cerr << "usage: " << argv[0] << " --job JOB\n";
                return 2;
            }
            job_arg = argv[++i];
        } else if (arg.rfind("--job=", 0) == 0) {
            job_arg = arg.substr(6);
        } else if (arg == "--langs" || arg == "-l") {
            if (i + 1 >= argc) {
                std::cerr << "usage: " << argv[0] << " --langs LANGS\n";
                return 2;
            }
            langs_arg = argv[++i];
        } else if (arg.rfind("--langs=", 0) == 0) {
            langs_arg = arg.substr(8);
        } else if (arg == "--weight" || arg == "-w") {
            if (i + 1 >= argc) {
                std::cerr << "usage: " << argv[0] << " --weight {light,medium,heavy}\n";
                return 2;
            }
            forced_weight = argv[++i];
        } else if (arg.rfind("--weight=", 0) == 0) {
            forced_weight = arg.substr(9);
        } else if (arg == "--execute" || arg == "-x") {
            execute = true;
        } else {
            std::cerr << "unrecognized arguments: " << arg << '\n';
            return 2;
        }
    }

    if (!job_arg) {
        std::cerr << "the following arguments are required: --job/-j\n";
        return 2;
    }

    if (forced_weight && *forced_weight != "light" &&
        *forced_weight != "medium" && *forced_weight != "heavy") {
        std::cerr << "invalid choice: '" << *forced_weight
                  << "' (choose from 'light', 'medium', 'heavy')\n";
        return 2;
    }

    std::filesystem::path job_path(*job_arg);
    if (!std::filesystem::exists(job_path)) {
        std::cout << "❌ Job not found: " << job_path.string() << '\n';
        return 1;
    }

    JobDispatcher dispatcher;
    std::vector<std::string> target_langs = split_languages(langs_arg);

    std::string weight = forced_weight
        ? *forced_weight
        : dispatcher.get_job_weight(job_path, target_langs.size());

    auto selected_node = dispatcher.select_node(weight);
    std::uintmax_t size = std::filesystem::file_size(job_path);

    std::string joined_languages;
    for (std::size_t i = 0; i < target_langs.size(); ++i) {
        if (i) joined_languages += ", ";
        joined_languages += target_langs[i];
    }

    std::cout << "📦 Job Dispatch Information\n";
    std::cout << std::string(50, '=') << '\n';
    std::cout << "Job: " << job_path.string() << '\n';
    std::cout << "Size: " << size << " bytes\n";
    std::cout << "Target langs: " << joined_languages << '\n';
    std::cout << "Job weight: " << weight << '\n';
    std::cout << "Selected node: " << (selected_node ? *selected_node : "None") << '\n';
    std::cout << std::string(50, '=') << '\n';

    if (execute) {
        std::cerr << "\nTranslation dispatch on "
                  << (selected_node ? *selected_node : "None")
                  << " is not implemented.\n";
        return 1;
    }

    std::cout << "\n💡 To execute: " << argv[0] << " --job " << *job_arg << " --execute\n";
    return 0;
}
