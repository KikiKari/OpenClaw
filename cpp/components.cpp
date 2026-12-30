// abstraction-provenance: {"artifact_sha256": "d1b4c72304f5408548092abe3c1a156bcdd520dca03333d7dc5586c1a3427a99", "source_sha256": "db924e0690ebb1828086a3647ae073c3959f9a0ddf48814dea75068fb2038ce8", "target_language": "cpp"}
// components.css — portiert nach cpp
// Quelle: css, Manager: components.css
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

#include <fstream>
#include <iostream>
#include <string>
#include <utility>
#include <vector>

struct CssNode {
    enum class Kind {
        Statement,
        Block,
        Comment
    };

    Kind kind;
    std::string text;
    std::vector<CssNode> children;
};

class CssParser {
public:
    explicit CssParser(std::string source) : source_(std::move(source)) {}

    std::vector<CssNode> parse() {
        return parseItems(false);
    }

    bool succeeded() const {
        return succeeded_;
    }

private:
    std::string source_;
    std::size_t position_ = 0;
    bool succeeded_ = true;

    static bool isWhitespace(char c) {
        return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f';
    }

    void skipWhitespace() {
        while (position_ < source_.size() && isWhitespace(source_[position_])) {
            ++position_;
        }
    }

    std::string readComment() {
        const std::size_t start = position_;
        position_ += 2;

        while (position_ + 1 < source_.size() &&
               !(source_[position_] == '*' && source_[position_ + 1] == '/')) {
            ++position_;
        }

        if (position_ + 1 >= source_.size()) {
            succeeded_ = false;
            position_ = source_.size();
            return source_.substr(start);
        }

        position_ += 2;
        return source_.substr(start, position_ - start);
    }

    static std::string trim(std::string text) {
        std::size_t first = 0;
        while (first < text.size() && isWhitespace(text[first])) {
            ++first;
        }

        std::size_t last = text.size();
        while (last > first && isWhitespace(text[last - 1])) {
            --last;
        }

        return text.substr(first, last - first);
    }

    std::vector<CssNode> parseItems(bool insideBlock) {
        std::vector<CssNode> nodes;

        while (position_ < source_.size()) {
            skipWhitespace();

            if (position_ >= source_.size()) {
                break;
            }

            if (source_[position_] == '}') {
                if (insideBlock) {
                    ++position_;
                    return nodes;
                }
                succeeded_ = false;
                ++position_;
                continue;
            }

            if (position_ + 1 < source_.size() &&
                source_[position_] == '/' && source_[position_ + 1] == '*') {
                nodes.push_back({CssNode::Kind::Comment, readComment(), {}});
                continue;
            }

            std::string prelude;
            char quote = '\0';
            bool escaped = false;
            int parentheses = 0;
            int brackets = 0;

            while (position_ < source_.size()) {
                const char c = source_[position_];

                if (quote != '\0') {
                    prelude.push_back(c);
                    ++position_;

                    if (escaped) {
                        escaped = false;
                    } else if (c == '\\') {
                        escaped = true;
                    } else if (c == quote) {
                        quote = '\0';
                    }
                    continue;
                }

                if (position_ + 1 < source_.size() &&
                    c == '/' && source_[position_ + 1] == '*') {
                    prelude += readComment();
                    continue;
                }

                if (c == '"' || c == '\'') {
                    quote = c;
                    prelude.push_back(c);
                    ++position_;
                    continue;
                }

                if (c == '(') {
                    ++parentheses;
                    prelude.push_back(c);
                    ++position_;
                    continue;
                }

                if (c == ')' && parentheses > 0) {
                    --parentheses;
                    prelude.push_back(c);
                    ++position_;
                    continue;
                }

                if (c == '[') {
                    ++brackets;
                    prelude.push_back(c);
                    ++position_;
                    continue;
                }

                if (c == ']' && brackets > 0) {
                    --brackets;
                    prelude.push_back(c);
                    ++position_;
                    continue;
                }

                if (parentheses == 0 && brackets == 0 &&
                    (c == '{' || c == ';' || c == '}')) {
                    break;
                }

                prelude.push_back(c);
                ++position_;
            }

            prelude = trim(std::move(prelude));

            if (position_ >= source_.size()) {
                if (!prelude.empty()) {
                    nodes.push_back({CssNode::Kind::Statement, std::move(prelude), {}});
                }
                break;
            }

            const char delimiter = source_[position_];

            if (delimiter == '{') {
                ++position_;
                CssNode block{CssNode::Kind::Block, std::move(prelude), {}};
                block.children = parseItems(true);
                nodes.push_back(std::move(block));
                continue;
            }

            if (delimiter == ';') {
                ++position_;
                if (!prelude.empty()) {
                    nodes.push_back({CssNode::Kind::Statement, std::move(prelude), {}});
                }
                continue;
            }

            if (delimiter == '}') {
                if (!prelude.empty()) {
                    nodes.push_back({CssNode::Kind::Statement, std::move(prelude), {}});
                }
                if (insideBlock) {
                    ++position_;
                    return nodes;
                }
                succeeded_ = false;
                ++position_;
            }
        }

        if (insideBlock) {
            succeeded_ = false;
        }

        return nodes;
    }
};

static void writeIndent(std::ostream& output, int depth) {
    for (int i = 0; i < depth; ++i) {
        output << "  ";
    }
}

static void writeNodes(std::ostream& output, const std::vector<CssNode>& nodes, int depth) {
    for (const CssNode& node : nodes) {
        writeIndent(output, depth);

        if (node.kind == CssNode::Kind::Comment) {
            output << node.text << '\n';
        } else if (node.kind == CssNode::Kind::Statement) {
            output << node.text << ";\n";
        } else {
            output << node.text << " {\n";
            writeNodes(output, node.children, depth + 1);
            writeIndent(output, depth);
            output << "}\n";
        }
    }
}

int main(int argc, char* argv[]) {
    if (argc < 2 || argc > 3) {
        std::cerr << "Verwendung: " << argv[0]
                  << " <Ausgabedatei> [Eingabedatei]\n";
        return 2;
    }

    const std::string inputPath = argc == 3 ? argv[2] : "components.css";
    std::ifstream input(inputPath, std::ios::binary);

    if (!input) {
        std::cerr << "Eingabedatei kann nicht geoeffnet werden: " << inputPath << '\n';
        return 1;
    }

    const std::string source(
        (std::istreambuf_iterator<char>(input)),
        std::istreambuf_iterator<char>()
    );

    CssParser parser(source);
    const std::vector<CssNode> document = parser.parse();

    if (!parser.succeeded()) {
        std::cerr << "Die CSS-Datei ist syntaktisch nicht vollstaendig.\n";
        return 1;
    }

    std::ofstream output(argv[1], std::ios::binary);
    if (!output) {
        std::cerr << "Ausgabedatei kann nicht geoeffnet werden: " << argv[1] << '\n';
        return 1;
    }

    writeNodes(output, document, 0);

    if (!output) {
        std::cerr << "Fehler beim Schreiben der Ausgabedatei.\n";
        return 1;
    }

    return 0;
}
