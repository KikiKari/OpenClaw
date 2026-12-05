// abstraction-provenance: {"artifact_sha256": "feb0d6edf3acde7272cb1b128a37c87cc370dd913f4e5da9c03fb385e99bf2a6", "source_sha256": "47d390b58fc734629c213c66e58cb7f0c68bbd896bac294215d12289e5e21c07", "target_language": "c"}
// gateway-styles.css — portiert nach c
// Quelle: css, OpenClaw@main:examples/gateway-styles.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// Hilfsfunktion zum Schreiben einer Zeile in die Datei
static void write_line(FILE *fp, const char *line) {
    fprintf(fp, "%s\n", line);
}

// Erzeugt den gesamten CSS-Code und schreibt ihn in die angegebene Datei
int generate_gateway_styles(const char *filename) {
    FILE *fp = fopen(filename, "w");
    if (!fp) {
        perror("Fehler beim Öffnen der Datei");
        return 1;
    }

    write_line(fp, "/* OpenClaw Gateway Dashboard */");
    write_line(fp, "");
    write_line(fp, "*, *::before, *::after { box-sizing: border-box; margin: 0; padding: 0; }");
    write_line(fp, "");
    write_line(fp, ":root {");
    write_line(fp, "  --bg:       #0d1117;");
    write_line(fp, "  --surface:  #161b22;");
    write_line(fp, "  --border:   #30363d;");
    write_line(fp, "  --text:     #e6edf3;");
    write_line(fp, "  --muted:    #8b949e;");
    write_line(fp, "  --green:    #3fb950;");
    write_line(fp, "  --yellow:   #d29922;");
    write_line(fp, "  --red:      #f85149;");
    write_line(fp, "  --accent:   #58a6ff;");
    write_line(fp, "}");
    write_line(fp, "");
    write_line(fp, "body {");
    write_line(fp, "  background: var(--bg);");
    write_line(fp, "  color: var(--text);");
    write_line(fp, "  font-family: -apple-system, BlinkMacSystemFont, \"Segoe UI\", sans-serif;");
    write_line(fp, "  min-height: 100vh;");
    write_line(fp, "}");
    write_line(fp, "");
    write_line(fp, "header {");
    write_line(fp, "  display: flex;");
    write_line(fp, "  align-items: center;");
    write_line(fp, "  gap: 1rem;");
    write_line(fp, "  padding: 1.25rem 2rem;");
    write_line(fp, "  border-bottom: 1px solid var(--border);");
    write_line(fp, "  background: var(--surface);");
    write_line(fp, "}");
    write_line(fp, "");
    write_line(fp, "header h1 { font-size: 1.25rem; color: var(--accent); }");
    write_line(fp, "");
    write_line(fp, ".badge {");
    write_line(fp, "  padding: .25rem .75rem;");
    write_line(fp, "  border-radius: 999px;");
    write_line(fp, "  font-size: .75rem;");
    write_line(fp, "  font-weight: 600;");
    write_line(fp, "  background: var(--border);");
    write_line(fp, "  color: var(--muted);");
    write_line(fp, "}");
    write_line(fp, ".badge.ok    { background: #1a3a2a; color: var(--green); }");
    write_line(fp, ".badge.warn  { background: #3a2e0a; color: var(--yellow); }");
    write_line(fp, ".badge.error { background: #3a1010; color: var(--red); }");
    write_line(fp, "");
    write_line(fp, "main { padding: 2rem; max-width: 960px; margin: 0 auto; }");
    write_line(fp, "");
    write_line(fp, ".grid {");
    write_line(fp, "  display: grid;");
    write_line(fp, "  grid-template-columns: repeat(auto-fit, minmax(260px, 1fr));");
    write_line(fp, "  gap: 1rem;");
    write_line(fp, "  margin-bottom: 2rem;");
    write_line(fp, "}");
    write_line(fp, "");
    write_line(fp, ".card {");
    write_line(fp, "  background: var(--surface);");
    write_line(fp, "  border: 1px solid var(--border);");
    write_line(fp, "  border-radius: 8px;");
    write_line(fp, "  padding: 1.25rem;");
    write_line(fp, "  position: relative;");
    write_line(fp, "}");
    write_line(fp, "");
    write_line(fp, ".card h2   { font-size: 1rem; margin-bottom: .25rem; }");
    write_line(fp, ".card .endpoint { font-size: .8rem; color: var(--muted); }");
    write_line(fp, "");
    write_line(fp, ".status-dot {");
    write_line(fp, "  position: absolute;");
    write_line(fp, "  top: 1.25rem;");
    write_line(fp, "  right: 1.25rem;");
    write_line(fp, "  width: 10px;");
    write_line(fp, "  height: 10px;");
    write_line(fp, "  border-radius: 50%;");
    write_line(fp, "  background: var(--border);");
    write_line(fp, "}");
    write_line(fp, ".status-dot.green { background: var(--green); box-shadow: 0 0 6px var(--green); }");
    write_line(fp, ".status-dot.red   { background: var(--red);   box-shadow: 0 0 6px var(--red); }");
    write_line(fp, "");
    write_line(fp, ".metrics h2 { font-size: 1rem; margin-bottom: 1rem; }");
    write_line(fp, "");
    write_line(fp, "table {");
    write_line(fp, "  width: 100%;");
    write_line(fp, "  border-collapse: collapse;");
    write_line(fp, "  font-size: .875rem;");
    write_line(fp, "}");
    write_line(fp, "th, td {");
    write_line(fp, "  padding: .625rem 1rem;");
    write_line(fp, "  text-align: left;");
    write_line(fp, "  border-bottom: 1px solid var(--border);");
    write_line(fp, "}");
    write_line(fp, "th { color: var(--muted); font-weight: 500; }");
    write_line(fp, "tr:last-child td { border-bottom: none; }");

    fclose(fp);
    return 0;
}

int main(int argc, char *argv[]) {
    if (argc != 2) {
        fprintf(stderr, "Verwendung: %s <ausgabedatei>\n", argv[0]);
        return 1;
    }

    return generate_gateway_styles(argv[1]);
}
