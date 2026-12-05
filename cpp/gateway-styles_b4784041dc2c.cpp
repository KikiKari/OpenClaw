// abstraction-provenance: {"artifact_sha256": "96bafcfa8953e9634ad4efab541050a0300964f4e7cd84e799ea2c8a5aa0a545", "source_sha256": "47d390b58fc734629c213c66e58cb7f0c68bbd896bac294215d12289e5e21c07", "target_language": "cpp"}
// gateway-styles.css — portiert nach cpp
// Quelle: css, OpenClaw@main:examples/gateway-styles.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <vector>

void writeStyles(std::ostream& out) {
    out << "/* OpenClaw Gateway Dashboard */\n";
    out << "\n";
    out << "*, *::before, *::after { box-sizing: border-box; margin: 0; padding: 0; }\n";
    out << "\n";
    out << ":root {\n";
    out << "  --bg:       #0d1117;\n";
    out << "  --surface:  #161b22;\n";
    out << "  --border:   #30363d;\n";
    out << "  --text:     #e6edf3;\n";
    out << "  --muted:    #8b949e;\n";
    out << "  --green:    #3fb950;\n";
    out << "  --yellow:   #d29922;\n";
    out << "  --red:      #f85149;\n";
    out << "  --accent:   #58a6ff;\n";
    out << "}\n";
    out << "\n";
    out << "body {\n";
    out << "  background: var(--bg);\n";
    out << "  color: var(--text);\n";
    out << "  font-family: -apple-system, BlinkMacSystemFont, \"Segoe UI\", sans-serif;\n";
    out << "  min-height: 100vh;\n";
    out << "}\n";
    out << "\n";
    out << "header {\n";
    out << "  display: flex;\n";
    out << "  align-items: center;\n";
    out << "  gap: 1rem;\n";
    out << "  padding: 1.25rem 2rem;\n";
    out << "  border-bottom: 1px solid var(--border);\n";
    out << "  background: var(--surface);\n";
    out << "}\n";
    out << "\n";
    out << "header h1 { font-size: 1.25rem; color: var(--accent); }\n";
    out << "\n";
    out << ".badge {\n";
    out << "  padding: .25rem .75rem;\n";
    out << "  border-radius: 999px;\n";
    out << "  font-size: .75rem;\n";
    out << "  font-weight: 600;\n";
    out << "  background: var(--border);\n";
    out << "  color: var(--muted);\n";
    out << "}\n";
    out << ".badge.ok    { background: #1a3a2a; color: var(--green); }\n";
    out << ".badge.warn  { background: #3a2e0a; color: var(--yellow); }\n";
    out << ".badge.error { background: #3a1010; color: var(--red); }\n";
    out << "\n";
    out << "main { padding: 2rem; max-width: 960px; margin: 0 auto; }\n";
    out << "\n";
    out << ".grid {\n";
    out << "  display: grid;\n";
    out << "  grid-template-columns: repeat(auto-fit, minmax(260px, 1fr));\n";
    out << "  gap: 1rem;\n";
    out << "  margin-bottom: 2rem;\n";
    out << "}\n";
    out << "\n";
    out << ".card {\n";
    out << "  background: var(--surface);\n";
    out << "  border: 1px solid var(--border);\n";
    out << "  border-radius: 8px;\n";
    out << "  padding: 1.25rem;\n";
    out << "  position: relative;\n";
    out << "}\n";
    out << ".card h2   { font-size: 1rem; margin-bottom: .25rem; }\n";
    out << ".card .endpoint { font-size: .8rem; color: var(--muted); }\n";
    out << "\n";
    out << ".status-dot {\n";
    out << "  position: absolute;\n";
    out << "  top: 1.25rem;\n";
    out << "  right: 1.25rem;\n";
    out << "  width: 10px;\n";
    out << "  height: 10px;\n";
    out << "  border-radius: 50%;\n";
    out << "  background: var(--border);\n";
    out << "}\n";
    out << ".status-dot.green { background: var(--green); box-shadow: 0 0 6px var(--green); }\n";
    out << ".status-dot.red   { background: var(--red);   box-shadow: 0 0 6px var(--red); }\n";
    out << "\n";
    out << ".metrics h2 { font-size: 1rem; margin-bottom: 1rem; }\n";
    out << "\n";
    out << "table {\n";
    out << "  width: 100%;\n";
    out << "  border-collapse: collapse;\n";
    out << "  font-size: .875rem;\n";
    out << "}\n";
    out << "th, td {\n";
    out << "  padding: .625rem 1rem;\n";
    out << "  text-align: left;\n";
    out << "  border-bottom: 1px solid var(--border);\n";
    out << "}\n";
    out << "th { color: var(--muted); font-weight: 500; }\n";
    out << "tr:last-child td { border-bottom: none; }\n";
}

int main(int argc, char* argv[]) {
    if (argc != 2) {
        std::cerr << "Usage: " << argv[0] << " <output-file.css>\n";
        return 1;
    }

    std::ofstream out(argv[1]);
    if (!out.is_open()) {
        std::cerr << "Error: Cannot open file '" << argv[1] << "' for writing.\n";
        return 1;
    }

    writeStyles(out);
    out.close();

    return 0;
}
