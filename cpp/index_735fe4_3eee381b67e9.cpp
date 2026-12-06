// abstraction-provenance: {"artifact_sha256": "e294dfebdb7429f0d929fd60fac44d9780631495c9ce7e261f18b5ef9c60ec1b", "source_sha256": "735fe4b2c74b10f265f715cd4e85d574f46a7132d2e592703b5e712888470105", "target_language": "cpp"}
// index.html — portiert nach cpp
// Quelle: html, OpenClaw@main:index.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

#include <fstream>
#include <iostream>
#include <string>
#include <vector>

struct Attribute {
    std::string name;
    std::string value;
};

std::string renderAttributes(const std::vector<Attribute>& attrs) {
    std::string result;
    for (const auto& attr : attrs) {
        result += " " + attr.name + "=\"" + attr.value + "\"";
    }
    return result;
}

void writeLine(std::ostream& os, int indent, const std::string& content) {
    os << std::string(indent * 2, ' ') << content << "\n";
}

void writeMeta(std::ostream& os, int indent, const std::vector<Attribute>& attrs) {
    writeLine(os, indent, "<meta" + renderAttributes(attrs) + " />");
}

void writeLink(std::ostream& os, int indent, const std::vector<Attribute>& attrs) {
    writeLine(os, indent, "<link" + renderAttributes(attrs) + " />");
}

void writeMultilineMeta(std::ostream& os, int indent, const std::vector<Attribute>& attrs) {
    writeLine(os, indent, "<meta");
    for (const auto& attr : attrs) {
        writeLine(os, indent + 1, attr.name + "=\"" + attr.value + "\"");
    }
    writeLine(os, indent, "/>");
}

void writeComment(std::ostream& os, int indent, const std::vector<std::string>& lines) {
    writeLine(os, indent, "<!--");
    for (const auto& line : lines) {
        if (line.empty()) {
            os << "\n";
        } else {
            writeLine(os, indent + 1, line);
        }
    }
    writeLine(os, indent, "-->");
}

void generateHtml(std::ostream& os) {
    os << "<!DOCTYPE html>\n";
    writeLine(os, 0, "<html lang=\"de\">");
    writeLine(os, 1, "<head>");
    writeMeta(os, 2, {{"charset", "utf-8"}});
    writeLink(os, 2, {{"rel", "icon"}, {"href", "/favicon.ico"}});
    writeMeta(os, 2, {{"name", "viewport"}, {"content", "width=device-width, initial-scale=1"}});
    writeMeta(os, 2, {{"name", "theme-color"}, {"content", "#0b1020"}});
    writeMultilineMeta(os, 2, {{"name", "description"}, {"content", "OpenClaw Startseite für Repository, Dokumentation und Frontend-Branch."}});
    writeLink(os, 2, {{"rel", "apple-touch-icon"}, {"href", "/logo192.png"}});
    writeComment(os, 2, {
        "manifest.json provides metadata used when your web app is installed on a",
        "user's mobile device or desktop. See https://developers.google.com/web/fundamentals/web-app-manifest/"
    });
    writeLink(os, 2, {{"rel", "manifest"}, {"href", "/manifest.json"}});
    writeLine(os, 2, "<title>OpenClaw</title>");
    writeLine(os, 1, "</head>");
    writeLine(os, 1, "<body>");
    writeLine(os, 2, "<noscript>You need to enable JavaScript to run this app.</noscript>");
    writeLine(os, 2, "<div id=\"root\"></div>");
    writeComment(os, 2, {
        "This HTML file is a template.",
        "If you open it directly in the browser, you will see an empty page.",
        "",
        "You can add webfonts, meta tags, or analytics to this file.",
        "The build step will place the bundled scripts into the <body> tag.",
        "",
        "To begin the development, run `npm start` or `yarn start`.",
        "To create a production bundle, use `npm run build` or `yarn build`."
    });
    writeLine(os, 1, "</body>");
    writeLine(os, 1, "<script type=\"module\" src=\"/src/index.jsx\"></script>");
    writeLine(os, 0, "</html>");
}

int main(int argc, char* argv[]) {
    if (argc < 2) {
        std::cerr << "Usage: " << argv[0] << " <output-file>\n";
        return 1;
    }
    std::ofstream out(argv[1], std::ios::binary);
    if (!out) {
        std::cerr << "Cannot open file: " << argv[1] << "\n";
        return 1;
    }
    generateHtml(out);
    out.close();
    return 0;
}
