// abstraction-provenance: {"artifact_sha256": "ef2164d48297e5f36282d9cf77d13a356f4fb81356d1323ba62bc233f3b4b2fb", "source_sha256": "daf22c296c801d3d533083361cc59fbdc22e5bfe528aa4bad1973b54cc5448a4", "target_language": "cpp"}
// index.css — portiert nach cpp
// Quelle: css, OpenClaw@main:src/index.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

#include <fstream>
#include <iostream>
#include <string>
#include <utility>
#include <vector>

struct Declaration {
    std::string property;
    std::string value;
};

struct Rule {
    std::string selector;
    std::vector<Declaration> declarations;
};

static void writeRule(std::ostream& out, const Rule& rule) {
    out << rule.selector << " {\n";
    for (const auto& declaration : rule.declarations) {
        out << "  " << declaration.property << ": " << declaration.value << ";\n";
    }
    out << "}\n";
}

int main(int argc, char* argv[]) {
    if (argc != 2) {
        std::cerr << "Usage: " << argv[0] << " <output.css>\n";
        return 1;
    }

    std::vector<Rule> rules;

    rules.push_back({
        "body",
        {
            {"margin", "0"},
            {"font-family", "-apple-system, BlinkMacSystemFont, 'Segoe UI', 'Roboto', 'Oxygen',\n    'Ubuntu', 'Cantarell', 'Fira Sans', 'Droid Sans', 'Helvetica Neue',\n    sans-serif"},
            {"-webkit-font-smoothing", "antialiased"},
            {"-moz-osx-font-smoothing", "grayscale"}
        }
    });

    rules.push_back({
        "code",
        {
            {"font-family", "source-code-pro, Menlo, Monaco, Consolas, 'Courier New',\n    monospace"}
        }
    });

    std::ofstream out(argv[1]);
    if (!out) {
        std::cerr << "Cannot open output file: " << argv[1] << "\n";
        return 1;
    }

    for (std::size_t i = 0; i < rules.size(); ++i) {
        writeRule(out, rules[i]);
        if (i + 1 < rules.size()) {
            out << "\n";
        }
    }

    return 0;
}
