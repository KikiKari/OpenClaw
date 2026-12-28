// abstraction-provenance: {"artifact_sha256": "77e320a365b580367ff8801b8c4c70b192189824fd6a3f560e748155cc2df5c3", "source_sha256": "d38a1b483644fdcb8d1b3d4826eb7c89f54ac769bf87debab3ab554e0544844f", "target_language": "cpp"}
// heapsnapshot-delta.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/.agents/skills/openclaw-test-heap-leaks/scripts/heapsnapshot-delta.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>
#include <map>
#include <set>
#include <algorithm>
#include <filesystem>
#include <iomanip>
#include <cstdint>
#include <optional>
#include <cctype>
#include <cmath>
#include <stdexcept>

namespace fs = std::filesystem;

// Helper functions
void fail(const std::string& message) {
    std::cerr << message << std::endl;
    std::exit(1);
}

std::string formatBytes(int64_t bytes) {
    if (std::abs(bytes) >= 1024LL * 1024) {
        return std::to_string(static_cast<int64_t>(std::round(bytes * 100.0 / (1024LL * 1024)))) + " MiB";
    }
    if (std::abs(bytes) >= 1024) {
        return std::to_string(static_cast<int64_t>(std::round(bytes * 10.0 / 1024))) + " KiB";
    }
    return std::to_string(bytes) + " B";
}

std::string formatDelta(int64_t bytes) {
    std::string sign = bytes >= 0 ? "+" : "-";
    return sign + formatBytes(std::abs(bytes));
}

std::string truncate(const std::string& text, size_t maxLength) {
    if (text.length() <= maxLength) return text;
    return text.substr(0, maxLength - 1) + "…";
}

// JsonStreamScanner class
class JsonStreamScanner {
public:
    explicit JsonStreamScanner(const std::string& filePath) {
        stream_.open(filePath, std::ios::in | std::ios::binary);
        if (!stream_.is_open()) {
            fail("Cannot open file: " + filePath);
        }
        buffer_.reserve(1024 * 1024);
    }

    ~JsonStreamScanner() {
        if (stream_.is_open()) {
            stream_.close();
        }
    }

    void compactBuffer() {
        if (offset_ > 65536) {
            buffer_ = buffer_.substr(offset_);
            offset_ = 0;
        }
    }

    void ensureAvailable(size_t count = 1) {
        while (!done_ && buffer_.length() - offset_ < count) {
            char buffer[1024 * 1024];
            stream_.read(buffer, sizeof(buffer));
            size_t bytesRead = stream_.gcount();
            if (bytesRead == 0) {
                done_ = true;
                break;
            }
            buffer_.append(buffer, bytesRead);
        }
    }

    std::optional<char> peek() {
        ensureAvailable(1);
        if (offset_ >= buffer_.length()) {
            return std::nullopt;
        }
        return buffer_[offset_];
    }

    std::optional<char> next() {
        ensureAvailable(1);
        if (offset_ >= buffer_.length()) {
            return std::nullopt;
        }
        char c = buffer_[offset_];
        offset_ += 1;
        compactBuffer();
        return c;
    }

    void skipWhitespace() {
        while (true) {
            auto c = peek();
            if (!c || !std::isspace(static_cast<unsigned char>(*c))) {
                return;
            }
            next();
        }
    }

    void expectChar(char expected) {
        auto c = next();
        if (!c || *c != expected) {
            fail("Expected '" + std::string(1, expected) + "' but found '" + (c ? std::string(1, *c) : "<eof>") + "'");
        }
    }

    void find(const std::string& sequence) {
        size_t matched = 0;
        while (true) {
            auto c = next();
            if (!c) {
                fail("Could not find '" + sequence + "'");
            }
            if (*c == sequence[matched]) {
                matched++;
                if (matched == sequence.length()) {
                    return;
                }
                continue;
            }
            matched = (*c == sequence[0]) ? 1 : 0;
            if (matched == sequence.length()) {
                return;
            }
        }
    }

    std::string readBalancedObject() {
        auto start = next();
        if (!start || *start != '{') {
            fail("Expected '{' but found '" + (start ? std::string(1, *start) : "<eof>") + "'");
        }
        std::string text = "{";
        int depth = 1;
        bool inString = false;
        bool escaped = false;
        while (depth > 0) {
            auto c = next();
            if (!c) {
                fail("Unexpected EOF while reading JSON object");
            }
            text += *c;
            if (inString) {
                if (escaped) {
                    escaped = false;
                } else if (*c == '\\') {
                    escaped = true;
                } else if (*c == '"') {
                    inString = false;
                }
                continue;
            }
            if (*c == '"') {
                inString = true;
            } else if (*c == '{') {
                depth++;
            } else if (*c == '}') {
                depth--;
            }
        }
        return text;
    }

    template<typename F>
    void parseNumberArray(F onValue) {
        skipWhitespace();
        expectChar('[');
        skipWhitespace();
        if (peek() && *peek() == ']') {
            next();
            return;
        }

        std::string token;
        size_t index = 0;
        auto flush = [&]() {
            if (token.empty()) {
                fail("Unexpected empty number token");
            }
            try {
                int64_t value = std::stoll(token);
                onValue(value, index);
            } catch (...) {
                fail("Invalid numeric token: " + token);
            }
            index++;
            token.clear();
        };

        while (true) {
            auto c = next();
            if (!c) {
                fail("Unexpected EOF while reading number array");
            }
            if (*c == ']') {
                flush();
                return;
            }
            if (*c == ',') {
                flush();
                continue;
            }
            if (std::isspace(static_cast<unsigned char>(*c))) {
                continue;
            }
            token += *c;
        }
    }

    std::string readJsonString() {
        expectChar('"');
        std::string value;
        while (true) {
            auto c = next();
            if (!c) {
                fail("Unexpected EOF while reading JSON string");
            }
            if (*c == '"') {
                return value;
            }
            if (*c != '\\') {
                value += *c;
                continue;
            }
            auto escaped = next();
            if (!escaped) {
                fail("Unexpected EOF while reading JSON string escape");
            }
            if (*escaped == 'u') {
                std::string hex;
                for (int i = 0; i < 4; i++) {
                    auto hexChar = next();
                    if (!hexChar) {
                        fail("Unexpected EOF while reading JSON unicode escape");
                    }
                    hex += *hexChar;
                }
                int codePoint = std::stoi(hex, nullptr, 16);
                value += static_cast<char>(codePoint);
                continue;
            }
            switch (*escaped) {
                case 'b': value += '\b'; break;
                case 'f': value += '\f'; break;
                case 'n': value += '\n'; break;
                case 'r': value += '\r'; break;
                case 't': value += '\t'; break;
                default: value += *escaped; break;
            }
        }
    }

    template<typename F>
    void parseStringArray(F onValue) {
        skipWhitespace();
        expectChar('[');
        skipWhitespace();
        if (peek() && *peek() == ']') {
            next();
            return;
        }

        size_t index = 0;
        while (true) {
            std::string value = readJsonString();
            onValue(value, index);
            index++;
            skipWhitespace();
            auto separator = next();
            if (!separator) {
                fail("Unexpected EOF while reading string array");
            }
            if (*separator == ']') {
                return;
            }
            if (*separator != ',') {
                fail("Expected ',' or ']' but found '" + std::string(1, *separator) + "'");
            }
            skipWhitespace();
        }
    }

private:
    std::ifstream stream_;
    std::string buffer_;
    size_t offset_ = 0;
    bool done_ = false;
};

// Helper to parse heap filename
struct HeapFileInfo {
    std::string filePath;
    int pid;
    std::string stamp;
    int sequence;
};

std::optional<HeapFileInfo> parseHeapFilename(const std::string& filePath) {
    std::string base = fs::path(filePath).filename().string();
    std::regex pattern(R"(^Heap\.(?<stamp>\d{8}\.\d{6})\.(?<pid>\d+)\.0\.(?<seq>\d+)\.heapsnapshot$)");
    std::smatch match;
    if (std::regex_search(base, match, pattern)) {
        return HeapFileInfo{
            filePath,
            std::stoi(match["pid"].str()),
            match["stamp"].str(),
            std::stoi(match["seq"].str())
        };
    }
    return std::nullopt;
}

// Summary structure
struct SummaryEntry {
    std::string type;
    std::string name;
    int64_t selfSize;
    int64_t count;
};

struct Summary {
    int64_t nodeCount = 0;
    std::map<std::string, SummaryEntry> summary;
};

Summary buildSummary(const std::string& filePath) {
    JsonStreamScanner scanner(filePath);
    scanner.find("\"snapshot\":");
    scanner.skipWhitespace();
    std::string metaObjectText = scanner.readBalancedObject();
    // Since we cannot use a JSON library, we will parse the meta manually
    // For simplicity, we assume the structure is standard and extract needed fields
    // This is a simplified parser for the meta section
    // In practice, a full JSON parser would be needed for robustness
    // Here we assume the meta is well-formed and extract the needed parts

    // Extract node_fields
    scanner.find("\"node_fields\":");
    scanner.skipWhitespace();
    std::string nodeFieldsText = scanner.readBalancedObject();
    std::vector<std::string> nodeFields;
    // Parse node_fields array manually
    {
        std::istringstream iss(nodeFieldsText);
        char c;
        while (iss >> c && c != '[');
        std::string token;
        while (iss >> c) {
            if (c == ']') break;
            if (c == '"') {
                std::string field;
                while (iss >> c && c != '"') {
                    if (c == '\\') {
                        char next;
                        iss >> next;
                        if (next == 'u') {
                            std::string hex;
                            for (int i = 0; i < 4; i++) {
                                iss >> c;
                                hex += c;
                            }
                            field += static_cast<char>(std::stoi(hex, nullptr, 16));
                        } else {
                            field += next;
                        }
                    } else {
                        field += c;
                    }
                }
                nodeFields.push_back(field);
            }
        }
    }

    // Extract node_types
    scanner.find("\"node_types\":");
    scanner.skipWhitespace();
    std::string nodeTypesText = scanner.readBalancedObject();
    std::vector<std::string> nodeTypes;
    {
        std::istringstream iss(nodeTypesText);
        char c;
        while (iss >> c && c != '[');
        std::string token;
        while (iss >> c) {
            if (c == ']') break;
            if (c == '"') {
                std::string type;
                while (iss >> c && c != '"') {
                    if (c == '\\') {
                        char next;
                        iss >> next;
                        if (next == 'u') {
                            std::string hex;
                            for (int i = 0; i < 4; i++) {
                                iss >> c;
                                hex += c;
                            }
                            type += static_cast<char>(std::stoi(hex, nullptr, 16));
                        } else {
                            type += next;
                        }
                    } else {
                        type += c;
                    }
                }
                nodeTypes.push_back(type);
            }
        }
    }

    // Find indices
    auto typeIndex = std::find(nodeFields.begin(), nodeFields.end(), "type") - nodeFields.begin();
    auto nameIndex = std::find(nodeFields.begin(), nodeFields.end(), "name") - nodeFields.begin();
    auto selfSizeIndex = std::find(nodeFields.begin(), nodeFields.end(), "self_size") - nodeFields.begin();

    if (typeIndex >= nodeFields.size() || nameIndex >= nodeFields.size() || selfSizeIndex >= nodeFields.size()) {
        fail("Unsupported heap snapshot schema: " + filePath);
    }

    // Parse nodes
    scanner.find("\"nodes\":");
    scanner.skipWhitespace();
    std::map<std::string, SummaryEntry> summaryByIndex;
    int64_t nodeCount = 0;
    int64_t currentTypeId = 0, currentNameId = 0, currentSelfSize = 0;

    scanner.parseNumberArray([&](int64_t value, size_t index) {
        size_t fieldIndex = index % nodeFields.size();
        if (fieldIndex == typeIndex) {
            currentTypeId = value;
        } else if (fieldIndex == nameIndex) {
            currentNameId = value;
        } else if (fieldIndex == selfSizeIndex) {
            currentSelfSize = value;
        }
        if (fieldIndex == nodeFields.size() - 1) {
            std::string key = std::to_string(currentTypeId) + "\t" + std::to_string(currentNameId);
            auto it = summaryByIndex.find(key);
            if (it == summaryByIndex.end()) {
                summaryByIndex[key] = SummaryEntry{
                    nodeTypes[currentTypeId],
                    "", // name will be filled later
                    currentSelfSize,
                    1
                };
            } else {
                it->second.selfSize += currentSelfSize;
                it->second.count += 1;
            }
            nodeCount++;
        }
    });

    // Parse strings
    scanner.find("\"strings\":");
    scanner.skipWhitespace();
    std::map<int64_t, std::string> nameStrings;
    std::set<int64_t> requiredNameIds;
    for (const auto& entry : summaryByIndex) {
        if (entry.second.nameId >= 0) {
            requiredNameIds.insert(entry.second.nameId);
        }
    }

    scanner.parseStringArray([&](const std::string& value, size_t index) {
        if (requiredNameIds.count(index)) {
            nameStrings[index] = value;
        }
    });

    // Build final summary
    Summary summary;
    summary.nodeCount = nodeCount;
    for (const auto& [key, entry] : summaryByIndex) {
        std::string name = nameStrings.count(entry.nameId) ? nameStrings[entry.nameId] : "";
        summary.summary[key] = SummaryEntry{
            entry.type,
            name,
            entry.selfSize,
            entry.count
        };
    }

    return summary;
}

// Options structure
struct Options {
    int top = 30;
    int minKb = 64;
    std::string laneDir;
    std::optional<int> pid;
    std::vector<std::string> files;
};

Options parseArgs(const std::vector<std::string>& argv) {
    Options options;
    for (size_t i = 1; i < argv.size(); i++) {
        const std::string& arg = argv[i];
        if (arg == "--top") {
            if (i + 1 >= argv.size()) fail("--top requires a value");
            options.top = std::stoi(argv[++i]);
        } else if (arg == "--min-kb") {
            if (i + 1 >= argv.size()) fail("--min-kb requires a value");
            options.minKb = std::stoi(argv[++i]);
        } else if (arg == "--lane-dir") {
            if (i + 1 >= argv.size()) fail("--lane-dir requires a value");
            options.laneDir = argv[++i];
        } else if (arg == "--pid") {
            if (i + 1 >= argv.size()) fail("--pid requires a value");
            options.pid = std::stoi(argv[++i]);
        } else {
            options.files.push_back(arg);
        }
    }

    if (options.top <= 0) fail("--top must be a positive integer");
    if (options.minKb < 0) fail("--min-kb must be a non-negative integer");
    if (options.pid.has_value() && (*options.pid <= 0)) fail("--pid must be a positive integer");

    return options;
}

struct PairInfo {
    std::string before;
    std::string after;
    std::optional<int> pid;
    int snapshotCount;
};

PairInfo resolvePair(const Options& options) {
    if (!options.laneDir.empty()) {
        std::vector<HeapFileInfo> entries;
        for (const auto& entry : fs::directory_iterator(options.laneDir)) {
            auto info = parseHeapFilename(entry.path().string());
            if (info) {
                entries.push_back(*info);
            }
        }

        // Filter by pid if specified
        if (options.pid.has_value()) {
            entries.erase(
                std::remove_if(entries.begin(), entries.end(),
                    [&](const auto& e) { return e.pid != *options.pid; }),
                entries.end()
            );
        }

        if (entries.empty()) {
            fail("No matching heap snapshots found in " + options.laneDir);
        }

        // Sort by pid, stamp, sequence
        std::sort(entries.begin(), entries.end(), [](const auto& a, const auto& b) {
            if (a.pid != b.pid) return a.pid < b.pid;
            if (a.stamp != b.stamp) return a.stamp < b.stamp;
            return a.sequence < b.sequence;
        });

        // Group by pid
        std::map<int, std::vector<HeapFileInfo>> groups;
        for (const auto& entry : entries) {
            groups[entry.pid].push_back(entry);
        }

        // Find candidates with at least 2 snapshots
        std::vector<std::tuple<int, HeapFileInfo, HeapFileInfo, int>> candidates;
        for (const auto& [pid, group] : groups) {
            if (group.size() >= 2) {
                candidates.emplace_back(pid, group.front(), group.back(), group.size());
            }
        }

        if (candidates.empty()) {
            fail("Need at least two snapshots for one PID in " + options.laneDir);
        }

        // Sort by count descending, then pid ascending
        std::sort(candidates.begin(), candidates.end(), [](const auto& a, const auto& b) {
            if (std::get<3>(a) != std::get<3>(b)) return std::get<3>(a) > std::get<3>(b);
            return std::get<0>(a) < std::get<0>(b);
        });

        int chosenPid;
        HeapFileInfo before, after;
        int count;
        if (options.pid.has_value()) {
            auto it = std::find_if(candidates.begin(), candidates.end(),
                [&](const auto& c) { return std::get<0>(c) == *options.pid; });
            if (it == candidates.end()) {
                fail("No PID with at least two snapshots matched in " + options.laneDir);
            }
            chosenPid = std::get<0>(*it);
            before = std::get<1>(*it);
            after = std::get<2>(*it);
            count = std::get<3>(*it);
        } else {
            chosenPid = std::get<0>(candidates[0]);
            before = std::get<1>(candidates[0]);
            after = std::get<2>(candidates[0]);
            count = std::get<3>(candidates[0]);
        }

        return PairInfo{
            before.filePath,
            after.filePath,
            chosenPid,
            count
        };
    }

    if (options.files.size() != 2) {
        fail("Usage: heapsnapshot-delta <before.heapsnapshot> <after.heapsnapshot> [--top N] [--min-kb N]");
    }

    return PairInfo{
        options.files[0],
        options.files[1],
        std::nullopt,
        2
    };
}

int main(int argc, char* argv[]) {
    std::vector<std::string> args(argv, argv + argc);
    Options options = parseArgs(args);

    PairInfo pair = resolvePair(options);
    Summary before = buildSummary(pair.before);
    Summary after = buildSummary(pair.after);
    int64_t minBytes = static_cast<int64_t>(options.minKb) * 1024;

    std::vector<SummaryEntry> rows;
    for (const auto& [key, next] : after.summary) {
        auto it = before.summary.find(key);
        SummaryEntry previous;
        if (it != before.summary.end()) {
            previous = it->second;
        } else {
            previous = SummaryEntry{"", "", 0, 0};
        }

        int64_t sizeDelta = next.selfSize - previous.selfSize;
        int64_t countDelta = next.count - previous.count;

        if (sizeDelta < minBytes) continue;

        rows.push_back(SummaryEntry{
            next.type,
            next.name,
            sizeDelta,
            countDelta
        });
    }

    // Sort by sizeDelta descending, then countDelta descending
    std::sort(rows.begin(), rows.end(), [](const auto& a, const auto& b) {
        if (a.selfSize != b.selfSize) return a.selfSize > b.selfSize;
        return a.count > b.count;
    });

    std::cout << "before: " << pair.before << std::endl;
    std::cout << "after:  " << pair.after << std::endl;
    if (pair.pid.has_value()) {
        std::cout << "pid:    " << *pair.pid << " (" << pair.snapshotCount << " snapshots found)" << std::endl;
    }
    int64_t nodeDiff = after.nodeCount - before.nodeCount;
    std::cout << "nodes:   " << before.nodeCount << " -> " << after.nodeCount
              << " (" << (nodeDiff >= 0 ? "+" : "") << nodeDiff << ")" << std::endl;
    std::cout << "filter:  top=" << options.top << " min=" << options.minKb << " KiB" << std::endl;
    std::cout << std::endl;

    if (rows.empty()) {
        std::cout << "No entries exceeded the minimum delta." << std::endl;
        return 0;
    }

    for (size_t i = 0; i < std::min(static_cast<size_t>(options.top), rows.size()); i++) {
        const auto& row = rows[i];
        std::cout << std::setw(11) << formatDelta(row.selfSize)
                  << "  count " << (row.count >= 0 ? "+" : "") << row.count
                  << "  " << std::setw(16) << std::left << row.type
                  << " " << truncate(row.name, 96) << std::endl;
    }

    return 0;
}
