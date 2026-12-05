// abstraction-provenance: {"artifact_sha256": "c9b89858b708f885fcc76aab6ce1c92657ffb6b8edefe0402a44521772a4760b", "source_sha256": "08fdd65a33a6ec90261b4ce48be82ca8338400da1b321dfc70a57bedabfa45aa", "target_language": "cpp"}
// App.css — portiert nach cpp
// Quelle: css, OpenClaw@main:src/App.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

#include <fstream>
#include <iostream>
#include <string>
#include <utility>
#include <vector>

namespace css {

struct Declaration {
    std::string property;
    std::string value;
};

struct Rule {
    std::string selector;
    std::vector<Declaration> declarations;
};

class Stylesheet {
public:
    void add(Rule rule) { rules_.push_back(std::move(rule)); }

    std::string serialize() const {
        std::string out;
        for (std::size_t i = 0; i < rules_.size(); ++i) {
            const Rule& rule = rules_[i];
            out += rule.selector;
            out += " {\n";
            for (const Declaration& decl : rule.declarations) {
                out += "  ";
                out += decl.property;
                out += ':';
                if (!decl.value.empty() && decl.value.front() == '\n') {
                    out += decl.value;
                } else {
                    out += ' ';
                    out += decl.value;
                }
                out += ";\n";
            }
            out += "}\n";
            if (i + 1 < rules_.size()) {
                out += '\n';
            }
        }
        return out;
    }

private:
    std::vector<Rule> rules_;
};

}  // namespace css

static css::Rule makeRule(std::string selector,
                          std::vector<css::Declaration> declarations) {
    css::Rule rule;
    rule.selector = std::move(selector);
    rule.declarations = std::move(declarations);
    return rule;
}

static css::Stylesheet buildStylesheet() {
    css::Stylesheet sheet;

    sheet.add(makeRule(":root", {
        {"color-scheme", "dark"},
        {"font-family",
         "Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "
         "\"Segoe UI\", sans-serif"},
        {"background", "#0b1020"},
        {"color", "#eef2ff"},
    }));

    sheet.add(makeRule("*", {
        {"box-sizing", "border-box"},
    }));

    sheet.add(makeRule("body", {
        {"margin", "0"},
        {"min-width", "320px"},
        {"min-height", "100vh"},
        {"background",
         "\n"
         "    radial-gradient(circle at 20% 20%, rgba(56, 189, 248, 0.22), "
         "transparent 30rem),\n"
         "    radial-gradient(circle at 80% 10%, rgba(168, 85, 247, 0.2), "
         "transparent 28rem),\n"
         "    linear-gradient(135deg, #050816 0%, #111827 55%, #172033 100%)"},
    }));

    sheet.add(makeRule(".page-shell", {
        {"min-height", "100vh"},
        {"display", "grid"},
        {"place-items", "center"},
        {"padding", "2rem"},
    }));

    sheet.add(makeRule(".hero-card", {
        {"width", "min(100%, 56rem)"},
        {"padding", "clamp(2rem, 6vw, 4.5rem)"},
        {"border", "1px solid rgba(148, 163, 184, 0.28)"},
        {"border-radius", "2rem"},
        {"background", "rgba(15, 23, 42, 0.72)"},
        {"box-shadow", "0 2rem 6rem rgba(0, 0, 0, 0.35)"},
        {"backdrop-filter", "blur(18px)"},
    }));

    sheet.add(makeRule(".eyebrow", {
        {"margin", "0 0 1rem"},
        {"color", "#67e8f9"},
        {"font-size", "0.8rem"},
        {"font-weight", "700"},
        {"letter-spacing", "0.18em"},
        {"text-transform", "uppercase"},
    }));

    sheet.add(makeRule("h1", {
        {"margin", "0"},
        {"max-width", "12ch"},
        {"font-size", "clamp(2.75rem, 8vw, 6rem)"},
        {"line-height", "0.95"},
        {"letter-spacing", "-0.06em"},
    }));

    sheet.add(makeRule(".lead", {
        {"margin", "1.5rem 0 0"},
        {"max-width", "42rem"},
        {"color", "#cbd5e1"},
        {"font-size", "clamp(1.05rem, 2vw, 1.35rem)"},
        {"line-height", "1.65"},
    }));

    sheet.add(makeRule(".link-grid", {
        {"display", "grid"},
        {"gap", "0.85rem"},
        {"margin-top", "2rem"},
    }));

    sheet.add(makeRule(".link-grid a", {
        {"display", "flex"},
        {"align-items", "center"},
        {"justify-content", "space-between"},
        {"gap", "1rem"},
        {"padding", "1rem 1.15rem"},
        {"border", "1px solid rgba(148, 163, 184, 0.25)"},
        {"border-radius", "1rem"},
        {"color", "#f8fafc"},
        {"text-decoration", "none"},
        {"background", "rgba(255, 255, 255, 0.06)"},
    }));

    sheet.add(makeRule(".link-grid a:hover,\n.link-grid a:focus-visible", {
        {"border-color", "rgba(103, 232, 249, 0.75)"},
        {"outline", "none"},
        {"background", "rgba(103, 232, 249, 0.12)"},
    }));

    return sheet;
}

int main(int argc, char** argv) {
    if (argc < 2) {
        std::cerr << "Aufruf: " << argv[0] << " <ausgabedatei>\n";
        return 1;
    }

    const css::Stylesheet sheet = buildStylesheet();
    const std::string content = sheet.serialize();

    std::ofstream file(argv[1], std::ios::binary | std::ios::trunc);
    if (!file) {
        std::cerr << "Fehler: Datei kann nicht geschrieben werden: " << argv[1]
                  << "\n";
        return 1;
    }

    file.write(content.data(), static_cast<std::streamsize>(content.size()));
    if (!file) {
        std::cerr << "Fehler beim Schreiben der Datei: " << argv[1] << "\n";
        return 1;
    }

    return 0;
}
