// abstraction-provenance: {"artifact_sha256": "50036d362fa84140f84960552d3b918f550caf9a023cbe14ce8c88a727bc0936", "source_sha256": "04efde297083102c20b5caf33f76d4e5638a8f6b50c3d7c5e9b15e889a91b227", "target_language": "cpp"}
// html_translate.go — portiert nach cpp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/html_translate.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <algorithm>
#include <cctype>
#include <cstddef>
#include <string>
#include <utility>
#include <vector>

struct htmlReplacement {
    std::size_t Start;
    std::size_t Stop;
    std::string Value;
};

namespace html_translate_detail {

struct Line {
    std::size_t start;
    std::size_t contentEnd;
    std::size_t end;
};

enum class BlockKind {
    None,
    RawTag,
    Comment,
    ProcessingInstruction,
    Declaration,
    CData,
    BlankLineTerminated
};

struct BlockStart {
    BlockKind kind = BlockKind::None;
    std::string tag;
};

struct HTMLToken {
    enum class Kind {
        Text,
        StartTag,
        EndTag,
        SelfClosingTag,
        Other
    };

    Kind kind;
    std::size_t end;
    std::string tag;
};

inline char asciiLower(char c) {
    if (c >= 'A' && c <= 'Z') {
        return static_cast<char>(c - 'A' + 'a');
    }
    return c;
}

inline std::string lowercase(std::string value) {
    for (char& c : value) {
        c = asciiLower(c);
    }
    return value;
}

inline bool startsWithInsensitive(const std::string& value,
                                  std::size_t pos,
                                  const std::string& prefix) {
    if (pos + prefix.size() > value.size()) {
        return false;
    }
    for (std::size_t i = 0; i < prefix.size(); ++i) {
        if (asciiLower(value[pos + i]) != asciiLower(prefix[i])) {
            return false;
        }
    }
    return true;
}

inline bool isTagBoundary(char c) {
    return std::isspace(static_cast<unsigned char>(c)) || c == '/' || c == '>';
}

inline std::vector<Line> splitLines(const std::string& source) {
    std::vector<Line> lines;
    std::size_t start = 0;

    while (start < source.size()) {
        std::size_t pos = start;
        while (pos < source.size() && source[pos] != '\n') {
            ++pos;
        }

        std::size_t contentEnd = pos;
        if (contentEnd > start && source[contentEnd - 1] == '\r') {
            --contentEnd;
        }

        std::size_t end = pos < source.size() ? pos + 1 : pos;
        lines.push_back({start, contentEnd, end});
        start = end;
    }

    return lines;
}

inline bool isBlankLine(const std::string& source, const Line& line) {
    for (std::size_t i = line.start; i < line.contentEnd; ++i) {
        if (source[i] != ' ' && source[i] != '\t' && source[i] != '\r' &&
            source[i] != '\n' && source[i] != '\f') {
            return false;
        }
    }
    return true;
}

inline std::size_t indentation(const std::string& source, const Line& line) {
    std::size_t pos = line.start;
    while (pos < line.contentEnd && source[pos] == ' ') {
        ++pos;
    }
    return pos - line.start;
}

inline bool isBlockTag(const std::string& tag) {
    static const char* const tags[] = {
        "address", "article", "aside", "base", "basefont", "blockquote",
        "body", "caption", "center", "col", "colgroup", "dd", "details",
        "dialog", "dir", "div", "dl", "dt", "fieldset", "figcaption",
        "figure", "footer", "form", "frame", "frameset", "h1", "h2", "h3",
        "h4", "h5", "h6", "head", "header", "hr", "html", "iframe",
        "legend", "li", "link", "main", "menu", "menuitem", "meta", "nav",
        "noframes", "ol", "optgroup", "option", "p", "param", "search",
        "section", "summary", "table", "tbody", "td", "tfoot", "th",
        "thead", "title", "tr", "track", "ul"
    };

    for (const char* candidate : tags) {
        if (tag == candidate) {
            return true;
        }
    }
    return false;
}

inline bool parseTagName(const std::string& source,
                         std::size_t pos,
                         std::size_t limit,
                         std::string& tag,
                         std::size_t& afterName,
                         bool& closing) {
    if (pos >= limit || source[pos] != '<') {
        return false;
    }

    std::size_t i = pos + 1;
    closing = false;
    if (i < limit && source[i] == '/') {
        closing = true;
        ++i;
    }

    if (i >= limit ||
        !std::isalpha(static_cast<unsigned char>(source[i]))) {
        return false;
    }

    const std::size_t nameStart = i;
    while (i < limit &&
           (std::isalnum(static_cast<unsigned char>(source[i])) ||
            source[i] == '-' || source[i] == ':')) {
        ++i;
    }

    tag = lowercase(source.substr(nameStart, i - nameStart));
    afterName = i;
    return true;
}

inline BlockStart detectHTMLBlockStart(const std::string& source,
                                       const Line& line,
                                       bool paragraphCanContinue) {
    const std::size_t indent = indentation(source, line);
    if (indent > 3) {
        return {};
    }

    const std::size_t pos = line.start + indent;
    const std::size_t limit = line.contentEnd;
    if (pos >= limit || source[pos] != '<') {
        return {};
    }

    static const char* const rawTags[] = {
        "script", "pre", "style", "textarea"
    };
    for (const char* rawTag : rawTags) {
        const std::string tag(rawTag);
        const std::size_t tagPos = pos + 1;
        if (startsWithInsensitive(source, tagPos, tag) &&
            tagPos + tag.size() < limit &&
            isTagBoundary(source[tagPos + tag.size()])) {
            return {BlockKind::RawTag, tag};
        }
    }

    if (pos + 3 <= limit && source.compare(pos, 4, "<!--") == 0) {
        return {BlockKind::Comment, {}};
    }
    if (pos + 1 < limit && source[pos + 1] == '?') {
        return {BlockKind::ProcessingInstruction, {}};
    }
    if (pos + 2 < limit && source[pos + 1] == '!' &&
        std::isupper(static_cast<unsigned char>(source[pos + 2]))) {
        return {BlockKind::Declaration, {}};
    }
    if (pos + 9 <= limit && source.compare(pos, 9, "<![CDATA[") == 0) {
        return {BlockKind::CData, {}};
    }

    std::string tag;
    std::size_t afterName = 0;
    bool closing = false;
    if (!parseTagName(source, pos, limit, tag, afterName, closing) ||
        (afterName < limit && !isTagBoundary(source[afterName]))) {
        return {};
    }

    if (isBlockTag(tag)) {
        return {BlockKind::BlankLineTerminated, {}};
    }

    if (paragraphCanContinue) {
        return {};
    }

    std::size_t end = afterName;
    char quote = '\0';
    for (; end < limit; ++end) {
        const char c = source[end];
        if (quote != '\0') {
            if (c == quote) {
                quote = '\0';
            }
        } else if (c == '"' || c == '\'') {
            quote = c;
        } else if (c == '>') {
            return {BlockKind::BlankLineTerminated, {}};
        }
    }

    (void)closing;
    return {};
}

inline bool containsInsensitive(const std::string& source,
                                std::size_t start,
                                std::size_t end,
                                const std::string& needle) {
    if (needle.empty() || end > source.size() || start > end) {
        return false;
    }

    for (std::size_t i = start; i + needle.size() <= end; ++i) {
        if (startsWithInsensitive(source, i, needle)) {
            return true;
        }
    }
    return false;
}

inline bool hasRawTagClosingLine(const std::string& source,
                                 const Line& line,
                                 const std::string& tag) {
    const std::string closing = "</" + tag;
    for (std::size_t i = line.start; i + closing.size() <= line.contentEnd; ++i) {
        if (!startsWithInsensitive(source, i, closing)) {
            continue;
        }
        const std::size_t after = i + closing.size();
        if (after == line.contentEnd ||
            std::isspace(static_cast<unsigned char>(source[after])) ||
            source[after] == '>' || source[after] == '/') {
            return true;
        }
    }
    return false;
}

inline bool isUnicodeWhitespace(const std::string& value) {
    std::size_t i = 0;
    while (i < value.size()) {
        const unsigned char first = static_cast<unsigned char>(value[i]);
        unsigned int codepoint = 0;
        std::size_t length = 1;

        if (first < 0x80) {
            codepoint = first;
        } else if ((first & 0xE0) == 0xC0 && i + 1 < value.size()) {
            codepoint = (first & 0x1F) << 6;
            codepoint |= static_cast<unsigned char>(value[i + 1]) & 0x3F;
            length = 2;
        } else if ((first & 0xF0) == 0xE0 && i + 2 < value.size()) {
            codepoint = (first & 0x0F) << 12;
            codepoint |= (static_cast<unsigned char>(value[i + 1]) & 0x3F) << 6;
            codepoint |= static_cast<unsigned char>(value[i + 2]) & 0x3F;
            length = 3;
        } else if ((first & 0xF8) == 0xF0 && i + 3 < value.size()) {
            codepoint = (first & 0x07) << 18;
            codepoint |= (static_cast<unsigned char>(value[i + 1]) & 0x3F) << 12;
            codepoint |= (static_cast<unsigned char>(value[i + 2]) & 0x3F) << 6;
            codepoint |= static_cast<unsigned char>(value[i + 3]) & 0x3F;
            length = 4;
        } else {
            return false;
        }

        const bool whitespace =
            codepoint == 0x0009 || codepoint == 0x000A ||
            codepoint == 0x000B || codepoint == 0x000C ||
            codepoint == 0x000D || codepoint == 0x0020 ||
            codepoint == 0x0085 || codepoint == 0x00A0 ||
            codepoint == 0x1680 ||
            (codepoint >= 0x2000 && codepoint <= 0x200A) ||
            codepoint == 0x2028 || codepoint == 0x2029 ||
            codepoint == 0x202F || codepoint == 0x205F ||
            codepoint == 0x3000;

        if (!whitespace) {
            return false;
        }
        i += length;
    }
    return true;
}

inline bool shouldTranslateHTMLText(int skipDepth, const std::string& text) {
    return skipDepth == 0 && !isUnicodeWhitespace(text);
}

inline bool isSkipTag(const std::string& tag) {
    return tag == "code" || tag == "pre" || tag == "script" ||
           tag == "style";
}

inline bool isTagStart(const std::string& source, std::size_t pos) {
    if (pos >= source.size() || source[pos] != '<') {
        return false;
    }

    if (source.compare(pos, 4, "<!--") == 0 ||
        source.compare(pos, 2, "<?") == 0 ||
        source.compare(pos, 2, "<!") == 0) {
        return true;
    }

    std::string tag;
    std::size_t afterName = 0;
    bool closing = false;
    return parseTagName(source, pos, source.size(), tag, afterName, closing);
}

inline HTMLToken nextHTMLToken(const std::string& source, std::size_t pos) {
    const std::size_t size = source.size();

    if (pos >= size) {
        return {HTMLToken::Kind::Text, size, {}};
    }

    if (source.compare(pos, 4, "<!--") == 0) {
        const std::size_t close = source.find("-->", pos + 4);
        return {HTMLToken::Kind::Other,
                close == std::string::npos ? size : close + 3, {}};
    }

    if (source.compare(pos, 2, "<?") == 0 ||
        source.compare(pos, 2, "<!") == 0) {
        char quote = '\0';
        std::size_t end = pos + 2;
        for (; end < size; ++end) {
            const char c = source[end];
            if (quote != '\0') {
                if (c == quote) {
                    quote = '\0';
                }
            } else if (c == '"' || c == '\'') {
                quote = c;
            } else if (c == '>') {
                return {HTMLToken::Kind::Other, end + 1, {}};
            }
        }
        return {HTMLToken::Kind::Other, size, {}};
    }

    std::string tag;
    std::size_t afterName = 0;
    bool closing = false;
    if (!parseTagName(source, pos, size, tag, afterName, closing)) {
        return {HTMLToken::Kind::Text, pos + 1, {}};
    }

    char quote = '\0';
    std::size_t end = afterName;
    for (; end < size; ++end) {
        const char c = source[end];
        if (quote != '\0') {
            if (c == quote) {
                quote = '\0';
            }
        } else if (c == '"' || c == '\'') {
            quote = c;
        } else if (c == '>') {
            break;
        }
    }

    if (end == size) {
        return {HTMLToken::Kind::Text, pos + 1, {}};
    }

    if (closing) {
        return {HTMLToken::Kind::EndTag, end + 1, tag};
    }

    std::size_t last = end;
    while (last > afterName &&
           std::isspace(static_cast<unsigned char>(source[last - 1]))) {
        --last;
    }
    if (last > afterName && source[last - 1] == '/') {
        return {HTMLToken::Kind::SelfClosingTag, end + 1, tag};
    }

    return {HTMLToken::Kind::StartTag, end + 1, tag};
}

}  // namespace html_translate_detail

inline void sortHTMLReplacements(std::vector<htmlReplacement>& replacements) {
    std::sort(replacements.begin(), replacements.end(),
              [](const htmlReplacement& a, const htmlReplacement& b) {
                  return a.Start < b.Start;
              });
}

inline std::string applyHTMLReplacements(
    const std::string& body,
    std::vector<htmlReplacement> replacements) {
    if (replacements.empty()) {
        return body;
    }

    sortHTMLReplacements(replacements);
    std::string out;
    std::size_t last = 0;

    for (const auto& rep : replacements) {
        if (rep.Start < last || rep.Start > body.size() ||
            rep.Stop > body.size() || rep.Stop < rep.Start) {
            continue;
        }
        out.append(body, last, rep.Start - last);
        out += rep.Value;
        last = rep.Stop;
    }

    out.append(body, last, std::string::npos);
    return out;
}

template <typename Context, typename Translator>
inline std::string translateHTMLBlock(Context& ctx,
                                      Translator& translator,
                                      const std::string& htmlText,
                                      const std::string& srcLang,
                                      const std::string& tgtLang) {
    using html_translate_detail::HTMLToken;

    std::string out;
    std::size_t pos = 0;
    int skipDepth = 0;

    while (pos < htmlText.size()) {
        if (!html_translate_detail::isTagStart(htmlText, pos)) {
            std::size_t end = pos + 1;
            while (end < htmlText.size() &&
                   !html_translate_detail::isTagStart(htmlText, end)) {
                ++end;
            }

            const std::string raw = htmlText.substr(pos, end - pos);
            if (html_translate_detail::shouldTranslateHTMLText(skipDepth, raw)) {
                out += translator.Translate(ctx, raw, srcLang, tgtLang);
            } else {
                out += raw;
            }
            pos = end;
            continue;
        }

        const HTMLToken token = html_translate_detail::nextHTMLToken(htmlText, pos);
        const std::string raw = htmlText.substr(pos, token.end - pos);
        out += raw;

        if (token.kind == HTMLToken::Kind::StartTag &&
            html_translate_detail::isSkipTag(token.tag)) {
            ++skipDepth;
        } else if (token.kind == HTMLToken::Kind::EndTag &&
                   html_translate_detail::isSkipTag(token.tag) &&
                   skipDepth > 0) {
            --skipDepth;
        }

        pos = token.end;
    }

    return out;
}

template <typename Context, typename Translator>
inline std::string translateHTMLBlocks(Context& ctx,
                                       Translator& translator,
                                       const std::string& body,
                                       const std::string& srcLang,
                                       const std::string& tgtLang) {
    using namespace html_translate_detail;

    const std::vector<Line> lines = splitLines(body);
    std::vector<htmlReplacement> replacements;
    replacements.reserve(8);

    bool paragraphCanContinue = false;
    std::size_t lineIndex = 0;

    while (lineIndex < lines.size()) {
        if (isBlankLine(body, lines[lineIndex])) {
            paragraphCanContinue = false;
            ++lineIndex;
            continue;
        }

        const BlockStart block =
            detectHTMLBlockStart(body, lines[lineIndex], paragraphCanContinue);

        if (block.kind == BlockKind::None) {
            paragraphCanContinue = true;
            ++lineIndex;
            continue;
        }

        const std::size_t firstLine = lineIndex;
        std::size_t lastLine = lineIndex;

        if (block.kind == BlockKind::RawTag) {
            while (lastLine + 1 < lines.size() &&
                   !hasRawTagClosingLine(body, lines[lastLine], block.tag)) {
                ++lastLine;
            }
        } else if (block.kind == BlockKind::Comment ||
                   block.kind == BlockKind::ProcessingInstruction ||
                   block.kind == BlockKind::Declaration ||
                   block.kind == BlockKind::CData) {
            const char* terminator = nullptr;
            switch (block.kind) {
                case BlockKind::Comment:
                    terminator = "-->";
                    break;
                case BlockKind::ProcessingInstruction:
                    terminator = "?>";
                    break;
                case BlockKind::Declaration:
                    terminator = ">";
                    break;
                case BlockKind::CData:
                    terminator = "]]>";
                    break;
                default:
                    break;
            }

            const std::string endMarker(terminator);
            bool found = false;
            while (lastLine < lines.size()) {
                if (containsInsensitive(body, lines[lastLine].start,
                                        lines[lastLine].contentEnd,
                                        endMarker)) {
                    found = true;
                    break;
                }
                ++lastLine;
            }
            if (!found) {
                lastLine = lines.size() - 1;
            }
        } else {
            while (lastLine + 1 < lines.size() &&
                   !isBlankLine(body, lines[lastLine + 1])) {
                ++lastLine;
            }
        }

        const std::size_t start = lines[firstLine].start;
        const std::size_t stop = lines[lastLine].end;
        if (start < stop) {
            const std::string htmlText = body.substr(start, stop - start);
            const std::string translated =
                translateHTMLBlock(ctx, translator, htmlText, srcLang, tgtLang);
            replacements.push_back({start, stop, translated});
        }

        lineIndex = lastLine + 1;
        paragraphCanContinue = false;
    }

    if (replacements.empty()) {
        return body;
    }

    return applyHTMLReplacements(body, std::move(replacements));
}
