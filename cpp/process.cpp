// abstraction-provenance: {"artifact_sha256": "28b2bc4aed7bdbf450051f05d61b597a87768867c8d4d42c742c6e37f7ddc53b", "source_sha256": "d00d873eeab51d166892e3bc7f2dd08b6f535b2c11988d1bb7bc0c123b76e82d", "target_language": "cpp"}
// process.go — portiert nach cpp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/process.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <yaml-cpp/yaml.h>

#include <algorithm>
#include <chrono>
#include <cctype>
#include <filesystem>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <optional>
#include <sstream>
#include <stdexcept>
#include <string>
#include <tuple>
#include <utility>

template <typename Context, typename Translator>
std::string translateSnippet(
    Context& ctx,
    Translator& translator,
    TranslationMemory* tm,
    const std::string& segmentID,
    const std::string& textValue,
    const std::string& srcLang,
    const std::string& tgtLang);

inline std::string processTimestampUTC() {
    const auto now = std::chrono::system_clock::now();
    const auto time = std::chrono::system_clock::to_time_t(now);
    std::tm utc{};
#ifdef _WIN32
    gmtime_s(&utc, &time);
#else
    gmtime_r(&time, &utc);
#endif
    std::ostringstream out;
    out << std::put_time(&utc, "%Y-%m-%dT%H:%M:%SZ");
    return out.str();
}

inline std::string processTrim(const std::string& value) {
    const auto first = value.find_first_not_of(" \t\n\r\f\v");
    if (first == std::string::npos) {
        return "";
    }
    const auto last = value.find_last_not_of(" \t\n\r\f\v");
    return value.substr(first, last - first + 1);
}

inline std::string processLower(std::string value) {
    std::transform(value.begin(), value.end(), value.begin(), [](unsigned char c) {
        return static_cast<char>(std::tolower(c));
    });
    return value;
}

inline std::string processReadFile(const std::filesystem::path& path) {
    std::ifstream file(path, std::ios::binary);
    if (!file) {
        throw std::runtime_error("failed to read file: " + path.string());
    }
    std::ostringstream content;
    content << file.rdbuf();
    if (file.bad()) {
        throw std::runtime_error("failed to read file: " + path.string());
    }
    return content.str();
}

inline void processWriteFile(const std::filesystem::path& path, const std::string& content) {
    std::ofstream file(path, std::ios::binary | std::ios::trunc);
    if (!file) {
        throw std::runtime_error("failed to write file: " + path.string());
    }
    file.write(content.data(), static_cast<std::streamsize>(content.size()));
    if (!file) {
        throw std::runtime_error("failed to write file: " + path.string());
    }
}

inline std::pair<std::string, std::string> splitFrontMatter(const std::string& content) {
    if (content.rfind("---", 0) != 0) {
        return {"", content};
    }

    std::vector<std::string> lines;
    std::size_t start = 0;
    for (;;) {
        const auto end = content.find('\n', start);
        if (end == std::string::npos) {
            lines.push_back(content.substr(start));
            break;
        }
        lines.push_back(content.substr(start, end - start));
        start = end + 1;
    }

    if (lines.size() < 2) {
        return {"", content};
    }

    std::size_t endIndex = lines.size();
    for (std::size_t i = 1; i < lines.size(); ++i) {
        if (processTrim(lines[i]) == "---") {
            endIndex = i;
            break;
        }
    }
    if (endIndex == lines.size()) {
        return {"", content};
    }

    std::string front;
    for (std::size_t i = 1; i < endIndex; ++i) {
        if (!front.empty()) {
            front += '\n';
        }
        front += lines[i];
    }

    std::string body;
    for (std::size_t i = endIndex + 1; i < lines.size(); ++i) {
        if (i != endIndex + 1) {
            body += '\n';
        }
        body += lines[i];
    }
    if (!body.empty() && body.front() == '\n') {
        body.erase(body.begin());
    }
    return {front, body};
}

inline std::string encodeFrontMatter(
    YAML::Node frontData,
    const std::string& relPath,
    const std::string& source) {
    if (!frontData || frontData.IsNull()) {
        frontData = YAML::Node(YAML::NodeType::Map);
    }
    if (!frontData.IsMap()) {
        throw std::runtime_error("frontmatter must be a YAML mapping");
    }

    YAML::Node i18n(YAML::NodeType::Map);
    i18n["source_path"] = relPath;
    i18n["source_hash"] = hashBytes(source);
    i18n["provider"] = docsPiProvider();
    i18n["model"] = docsPiModel();
    i18n["workflow"] = workflowVersion;
    i18n["generated_at"] = processTimestampUTC();
    frontData["x-i18n"] = i18n;

    const std::string encoded = YAML::Dump(frontData);
    return "---\n" + encoded + "\n---\n\n";
}

template <typename Context, typename Translator>
void translateFrontMatter(
    Context& ctx,
    Translator& translator,
    TranslationMemory* tm,
    YAML::Node& data,
    const std::string& relPath,
    const std::string& srcLang,
    const std::string& tgtLang) {
    if (!data || data.size() == 0) {
        return;
    }

    for (const std::string field : {"summary", "title"}) {
        YAML::Node value = data[field];
        if (!value || !value.IsScalar()) {
            continue;
        }
        const std::string text = value.as<std::string>();
        if (docsI18nVerboseLogs()) {
            std::clog << "docs-i18n: frontmatter start " << relPath
                      << " field=" << field << " bytes=" << text.size() << '\n';
        }
        const std::string translated = translateSnippet(
            ctx, translator, tm, relPath + ":frontmatter:" + field, text, srcLang, tgtLang);
        if (docsI18nVerboseLogs()) {
            std::clog << "docs-i18n: frontmatter done " << relPath
                      << " field=" << field << " out_bytes=" << translated.size() << '\n';
        }
        data[field] = translated;
    }

    YAML::Node readWhen = data["read_when"];
    if (!readWhen || !readWhen.IsSequence()) {
        return;
    }

    YAML::Node translated(YAML::NodeType::Sequence);
    for (std::size_t idx = 0; idx < readWhen.size(); ++idx) {
        const YAML::Node item = readWhen[idx];
        if (!item.IsScalar()) {
            translated.push_back(item);
            continue;
        }

        const std::string text = item.as<std::string>();
        if (docsI18nVerboseLogs()) {
            std::clog << "docs-i18n: frontmatter start " << relPath
                      << " field=read_when[" << idx << "] bytes=" << text.size() << '\n';
        }
        const std::string value = translateSnippet(
            ctx,
            translator,
            tm,
            relPath + ":frontmatter:read_when:" + std::to_string(idx),
            text,
            srcLang,
            tgtLang);
        if (docsI18nVerboseLogs()) {
            std::clog << "docs-i18n: frontmatter done " << relPath
                      << " field=read_when[" << idx << "] out_bytes=" << value.size() << '\n';
        }
        translated.push_back(value);
    }
    data["read_when"] = translated;
}

inline bool docsI18nVerboseLogs() {
    const char* raw = std::getenv("OPENCLAW_DOCS_I18N_VERBOSE_LOGS");
    const std::string value = processLower(raw ? processTrim(raw) : "");
    return value == "1" || value == "true" || value == "yes" || value == "on" ||
           value == "debug" || value == "verbose";
}

template <typename Context, typename Translator>
std::string translateSnippet(
    Context& ctx,
    Translator& translator,
    TranslationMemory* tm,
    const std::string& segmentID,
    const std::string& textValue,
    const std::string& srcLang,
    const std::string& tgtLang) {
    if (processTrim(textValue).empty()) {
        return textValue;
    }

    const std::string namespaceValue = cacheNamespace();
    const std::string textHash = hashText(textValue);
    const std::string ck = cacheKey(namespaceValue, srcLang, tgtLang, segmentID, textHash);

    if (auto entry = tm->Get(ck); entry.has_value()) {
        return entry->Translated;
    }

    std::string translated = translator.Translate(ctx, textValue, srcLang, tgtLang);
    bool shouldCache = true;
    try {
        validateFrontmatterScalarTranslation(textValue, translated);
    } catch (const std::exception& error) {
        std::clog << "docs-i18n: frontmatter fallback " << segmentID
                  << " reason=" << error.what() << '\n';
        translated = textValue;
        shouldCache = false;
    }

    TMEntry entry{
        ck,
        segmentID,
        segmentID,
        textHash,
        textValue,
        translated,
        docsPiProvider(),
        docsPiModel(),
        srcLang,
        tgtLang,
        processTimestampUTC()
    };
    if (shouldCache) {
        tm->Put(entry);
    }
    return translated;
}

inline void validateFrontmatterScalarTranslation(
    const std::string& source,
    const std::string& translated) {
    const std::string trimmed = processTrim(translated);
    if (trimmed.empty()) {
        throw std::runtime_error("empty translation");
    }

    const std::string lower = processLower(trimmed);
    if (lower.find("<frontmatter>") != std::string::npos ||
        lower.find("</frontmatter>") != std::string::npos ||
        lower.find("<body>") != std::string::npos ||
        lower.find("</body>") != std::string::npos) {
        throw std::runtime_error("tagged document wrapper detected");
    }
    if (trimmed.find("[[[FM_") != std::string::npos) {
        throw std::runtime_error("frontmatter marker leaked into scalar translation");
    }
    if (trimmed.find("\n---\n") != std::string::npos ||
        trimmed.rfind("---\n", 0) == 0) {
        throw std::runtime_error("yaml document boundary detected");
    }

    if (source.find('\n') == std::string::npos) {
        const auto newlineCount = static_cast<std::size_t>(
            std::count(trimmed.begin(), trimmed.end(), '\n'));
        if (newlineCount >= 3) {
            throw std::runtime_error("unexpected multiline expansion");
        }
    }

    const std::size_t sourceLen = processTrim(source).size();
    const std::size_t translatedLen = trimmed.size();
    if (sourceLen > 0) {
        const std::size_t limit = std::max<std::size_t>(sourceLen * 8 + 256, 512);
        if (translatedLen > limit) {
            throw std::runtime_error(
                "unexpected size expansion source=" + std::to_string(sourceLen) +
                " translated=" + std::to_string(translatedLen));
        }
    }

    for (const std::string key : {"title:", "summary:", "read_when:"}) {
        if (lower.find("\n" + key) != std::string::npos ||
            lower.rfind(key, 0) == 0) {
            throw std::runtime_error("frontmatter key leaked into scalar translation");
        }
    }
}

template <typename Context, typename Translator>
std::tuple<bool, std::string, std::optional<std::string>> processFile(
    Context& ctx,
    Translator& translator,
    TranslationMemory* tm,
    const std::string& docsRoot,
    const std::string& filePath,
    const std::string& srcLang,
    const std::string& tgtLang) {
    try {
        const auto resolved = resolveDocsPath(docsRoot, filePath);
        const std::filesystem::path absPath = resolved.first;
        const std::string relPath = resolved.second;
        const std::string content = processReadFile(absPath);

        auto [frontMatter, body] = splitFrontMatter(content);
        YAML::Node frontData(YAML::NodeType::Map);
        if (!frontMatter.empty()) {
            try {
                frontData = YAML::Load(frontMatter);
                if (!frontData || !frontData.IsMap()) {
                    throw std::runtime_error("frontmatter must be a YAML mapping");
                }
            } catch (const std::exception& error) {
                throw std::runtime_error(
                    "frontmatter parse failed for " + relPath + ": " + error.what());
            }
        }

        translateFrontMatter(ctx, translator, tm, frontData, relPath, srcLang, tgtLang);

        body = translateHTMLBlocks(ctx, translator, body, srcLang, tgtLang);
        auto segments = extractSegments(body, relPath);

        const std::string namespaceValue = cacheNamespace();
        for (auto& seg : segments) {
            seg.CacheKey = cacheKey(
                namespaceValue, srcLang, tgtLang, seg.SegmentID, seg.TextHash);
            if (auto entry = tm->Get(seg.CacheKey); entry.has_value()) {
                seg.Translated = entry->Translated;
                continue;
            }

            std::string translated;
            try {
                translated = translator.Translate(ctx, seg.Text, srcLang, tgtLang);
            } catch (const std::exception& error) {
                throw std::runtime_error(
                    "translate failed (" + relPath + "): " + error.what());
            }

            seg.Translated = translated;
            TMEntry entry{
                seg.CacheKey,
                seg.SegmentID,
                relPath,
                seg.TextHash,
                seg.Text,
                translated,
                docsPiProvider(),
                docsPiModel(),
                srcLang,
                tgtLang,
                processTimestampUTC()
            };
            tm->Put(entry);
        }

        const std::string translatedBody = applyTranslations(body, segments);
        const std::string updatedFront = encodeFrontMatter(frontData, relPath, content);

        const std::filesystem::path outputPath =
            std::filesystem::path(docsRoot) / tgtLang / relPath;
        std::filesystem::create_directories(outputPath.parent_path());
        processWriteFile(outputPath, updatedFront + translatedBody);

        return {false, outputPath.string(), std::nullopt};
    } catch (const std::exception& error) {
        return {false, "", std::string(error.what())};
    }
}
