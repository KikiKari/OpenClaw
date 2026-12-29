// abstraction-provenance: {"artifact_sha256": "f4b596f3d7ad92d8ea7e0b9ccd63881f56dce7e7351907940a639767c88cac59", "source_sha256": "f1fb75db28e47070c42c0b401c9bdae5ac468bcd98550232038e409983691fad", "target_language": "cpp"}
// chat.css — portiert nach cpp
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat.css
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <fstream>
#include <iostream>
#include <string>
#include <vector>

struct ImportRule {
    std::string path;

    void write(std::ostream& output) const {
        output << "@import \"./chat/" << path << "\";\n";
    }
};

int main(int argc, char* argv[]) {
    if (argc != 2) {
        std::cerr << "Usage: " << argv[0] << " <output-file>\n";
        return 1;
    }

    const std::vector<ImportRule> imports = {
        {"layout.css"},
        {"text.css"},
        {"grouped.css"},
        {"tool-cards.css"},
        {"sidebar.css"}
    };

    std::ofstream output(argv[1]);
    if (!output) {
        std::cerr << "Could not open output file: " << argv[1] << '\n';
        return 1;
    }

    for (const auto& rule : imports) {
        rule.write(output);
    }

    return output ? 0 : 1;
}
